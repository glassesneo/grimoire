package main

import (
	"context"
	"errors"
	"strings"
	"time"
	"unicode/utf16"
)

type FetchRouterDeps struct {
	HTTPDo       HTTPDoFunc
	Now          func() int64
	ReadTextFile ReadTextFileFunc
	Sleep        SleepFunc
}

type FetchRouterResponse struct {
	Items             []FetchItem     `json:"items"`
	ProviderRequestID string          `json:"providerRequestId,omitempty"`
	ProviderSessionID string          `json:"providerSessionId,omitempty"`
	Warnings          []any           `json:"warnings,omitempty"`
	Usage             []any           `json:"usage,omitempty"`
	UnsupportedHints  []string        `json:"unsupportedHints,omitempty"`
	Provider          FetchProviderID `json:"provider"`
	LatencyMs         int64           `json:"latencyMs"`
	RetryCount        int             `json:"retryCount"`
}

func findFetchProviderConfig(cfg RuntimeConfig, provider FetchProviderID) (ProviderConfig, error) {
	for _, p := range cfg.Providers {
		if p.ID == string(provider) {
			return p, nil
		}
	}
	return ProviderConfig{}, &ProviderError{Provider: string(provider), Category: "unavailable", Retryable: false}
}

func loadFetchCredential(ctx context.Context, provider FetchProviderID, path *string, readFn ReadTextFileFunc) (string, error) {
	if path == nil {
		return "", &ReadinessError{Category: "credential-not-configured", Provider: string(provider)}
	}
	raw, err := readFileWithContext(ctx, readFn, *path)
	if err != nil {
		if ctx.Err() != nil {
			return "", ctx.Err()
		}
		return "", &ReadinessError{Category: CredentialReadFailureCategory(err), Provider: string(provider)}
	}
	key := strings.TrimSpace(raw)
	if key == "" {
		return "", &ReadinessError{Category: "credential-empty", Provider: string(provider)}
	}
	return key, nil
}

func fetchRetryWaitMs(err error, defaultWaitMs int) int {
	var pe *ProviderError
	if !errors.As(err, &pe) {
		return 0
	}
	if pe.Status != 429 && pe.Status != 502 && pe.Status != 503 && pe.Status != 504 {
		return 0
	}
	var he *FetchHTTPError
	if errors.As(err, &he) && he.RetryWaitMs >= 0 {
		return he.RetryWaitMs
	}
	return defaultWaitMs
}

func applyTextBudget(items []FetchItem, maxCharsTotal int) ([]FetchItem, []any) {
	remaining := maxCharsTotal
	var warnings []any
	budgeted := make([]FetchItem, len(items))
	for i, item := range items {
		if item.Error != nil {
			budgeted[i] = item
			continue
		}
		truncated := false
		omittedChars := 0
		take := func(value string) (string, bool) {
			norm := NormalizeLineEndings(value)
			units := utf16.Encode([]rune(norm))
			if len(units) <= remaining {
				remaining -= len(units)
				return norm, true
			}
			kept := units[:remaining]
			omittedChars += len(units) - len(kept)
			remaining = 0
			truncated = true
			if len(kept) == 0 {
				return "", false
			}
			return string(utf16.Decode(kept)), true
		}

		next := FetchItem{
			InputIndex:       item.InputIndex,
			URL:              item.URL,
			Title:            item.Title,
			Source:           item.Source,
			ProviderMetadata: item.ProviderMetadata,
		}
		if item.Excerpts != nil {
			excerpts := []string{}
			for _, ex := range item.Excerpts {
				if v, ok := take(ex); ok {
					excerpts = append(excerpts, v)
				}
			}
			next.Excerpts = excerpts
		}
		if item.Content != nil {
			if v, ok := take(*item.Content); ok {
				c := v
				next.Content = &c
			}
		}
		if truncated {
			next.Truncated = true
			warnings = append(warnings, map[string]any{
				"inputIndex":   item.InputIndex,
				"reason":       "character-budget",
				"omittedChars": omittedChars,
			})
		}
		budgeted[i] = next
	}
	return budgeted, warnings
}

func RouteWebFetch(callerCtx context.Context, req NormalizedFetchRequest, cfg RuntimeConfig, deps FetchRouterDeps) (FetchRouterResponse, error) {
	provider := ProviderParallelExtract
	if req.Mode == FetchModeFull {
		provider = ProviderExaContents
	}
	startedAt := deps.Now()
	deadline := startedAt + int64(cfg.DeadlinesMs.Fetch)

	deadlineCtx, cancelDeadline := context.WithTimeout(context.Background(), time.Duration(cfg.DeadlinesMs.Fetch)*time.Millisecond)
	defer cancelDeadline()

	opCtx, cancelOp := context.WithCancel(callerCtx)
	defer cancelOp()
	stopWatch := context.AfterFunc(deadlineCtx, cancelOp)
	defer stopWatch()

	terminalError := func() error {
		if callerCtx.Err() != nil {
			return errors.New("web_fetch request aborted")
		}
		if deadlineCtx.Err() != nil || deps.Now() >= deadline {
			return &ProviderError{Provider: string(provider), Category: "timeout", Retryable: false}
		}
		return nil
	}

	provCfg, err := findFetchProviderConfig(cfg, provider)
	if err != nil {
		return FetchRouterResponse{}, err
	}
	if term := terminalError(); term != nil {
		return FetchRouterResponse{}, term
	}
	apiKey, err := loadFetchCredential(opCtx, provider, provCfg.APIKeyFile, deps.ReadTextFile)
	if err != nil {
		if term := terminalError(); term != nil {
			return FetchRouterResponse{}, term
		}
		return FetchRouterResponse{}, err
	}

	adapterDeps := FetchAdapterDeps{HTTPDo: deps.HTTPDo, Now: deps.Now}
	var adapter FetchAdapter
	if provider == ProviderParallelExtract {
		adapter = CreateParallelExtractAdapter(FetchAdapterConfig{Endpoint: provCfg.Endpoint, APIKey: apiKey}, adapterDeps)
	} else {
		adapter = CreateExaContentsAdapter(FetchAdapterConfig{Endpoint: provCfg.Endpoint, APIKey: apiKey}, adapterDeps)
	}

	retryCount := 0
	for {
		if term := terminalError(); term != nil {
			return FetchRouterResponse{}, term
		}
		resp, err := adapter.Fetch(opCtx, req)
		if err == nil {
			items, budgetWarnings := applyTextBudget(resp.Items, req.MaxCharsTotal)
			warnings := resp.Warnings
			if len(budgetWarnings) > 0 {
				warnings = append(append([]any{}, resp.Warnings...), budgetWarnings...)
			}
			latency := deps.Now() - startedAt
			if latency < 0 {
				latency = 0
			}
			return FetchRouterResponse{
				Items:             items,
				ProviderRequestID: resp.ProviderRequestID,
				ProviderSessionID: resp.ProviderSessionID,
				Warnings:          warnings,
				Usage:             resp.Usage,
				UnsupportedHints:  resp.UnsupportedHints,
				Provider:          provider,
				LatencyMs:         latency,
				RetryCount:        retryCount,
			}, nil
		}
		if term := terminalError(); term != nil {
			return FetchRouterResponse{}, term
		}
		if errors.Is(err, context.DeadlineExceeded) {
			return FetchRouterResponse{}, &ProviderError{Provider: string(provider), Category: "timeout", Retryable: false}
		}
		var pe *ProviderError
		if !errors.As(err, &pe) || !pe.Retryable || retryCount == 1 {
			return FetchRouterResponse{}, err
		}
		waitMs := fetchRetryWaitMs(err, cfg.Retry.DefaultWaitMs)
		if int64(waitMs) > deadline-deps.Now() {
			return FetchRouterResponse{}, &ProviderError{Provider: string(provider), Category: "timeout", Retryable: false}
		}
		if err := sleepWithContext(opCtx, deps.Sleep, waitMs); err != nil {
			if term := terminalError(); term != nil {
				return FetchRouterResponse{}, term
			}
			return FetchRouterResponse{}, &ProviderError{Provider: string(provider), Category: "timeout", Retryable: false}
		}
		retryCount = 1
	}
}
