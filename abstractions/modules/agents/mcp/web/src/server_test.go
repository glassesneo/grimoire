package main

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"sync"
	"testing"
	"time"
)

type testClient struct {
	pw      *io.PipeWriter
	mu      sync.Mutex
	replies []map[string]any
	notify  chan struct{}
	done    chan struct{}
}

func newTestClient(execute ToolExecutor) *testClient {
	prIn, pwIn := io.Pipe()
	prOut, pwOut := io.Pipe()
	c := &testClient{
		pw:     pwIn,
		notify: make(chan struct{}, 64),
		done:   make(chan struct{}),
	}
	go func() {
		defer pwOut.Close()
		Serve(prIn, pwOut, execute)
	}()
	go func() {
		defer close(c.done)
		scanner := bufio.NewScanner(prOut)
		scanner.Buffer(make([]byte, 64*1024), 4*1024*1024)
		for scanner.Scan() {
			var m map[string]any
			if err := json.Unmarshal(scanner.Bytes(), &m); err == nil {
				c.mu.Lock()
				c.replies = append(c.replies, m)
				c.mu.Unlock()
				select {
				case c.notify <- struct{}{}:
				default:
				}
			}
		}
	}()
	return c
}

func (c *testClient) send(msg any) {
	b, _ := json.Marshal(msg)
	b = append(b, '\n')
	_, _ = c.pw.Write(b)
}

func (c *testClient) close() {
	_ = c.pw.Close()
	<-c.done
}

func (c *testClient) waitReplies(t *testing.T, n int, timeout time.Duration) []map[string]any {
	t.Helper()
	deadline := time.After(timeout)
	for {
		c.mu.Lock()
		if len(c.replies) >= n {
			cp := make([]map[string]any, len(c.replies))
			copy(cp, c.replies)
			c.mu.Unlock()
			return cp
		}
		c.mu.Unlock()
		select {
		case <-c.notify:
		case <-deadline:
			c.mu.Lock()
			got := len(c.replies)
			c.mu.Unlock()
			t.Fatalf("timed out waiting for %d replies (got %d)", n, got)
		}
	}
}

func (c *testClient) snapshot() []map[string]any {
	c.mu.Lock()
	defer c.mu.Unlock()
	cp := make([]map[string]any, len(c.replies))
	copy(cp, c.replies)
	return cp
}

func makeCall(id any, name string, args any) map[string]any {
	return map[string]any{
		"jsonrpc": "2.0",
		"id":      id,
		"method":  "tools/call",
		"params": map[string]any{
			"name":      name,
			"arguments": args,
		},
	}
}

func TestStdioRejectsMalformedMessagesAndRemainsUsable(t *testing.T) {
	mustJSON := func(v any) string {
		b, _ := json.Marshal(v)
		return string(b)
	}
	messages := []string{
		"{",
		"null",
		"[]",
		"42",
		mustJSON(map[string]any{"jsonrpc": "1.0", "id": 8, "method": "ping"}),
		mustJSON(map[string]any{"jsonrpc": "2.0", "id": false, "method": "ping"}),
		mustJSON(map[string]any{"jsonrpc": "2.0", "id": "unknown", "method": "missing"}),
		mustJSON(map[string]any{"jsonrpc": "2.0", "id": 9, "method": "tools/call", "params": []any{}}),
		mustJSON(makeCall(10, "missing", map[string]any{"query": "synthetic"})),
		mustJSON(makeCall(11, "web_search", nil)),
		mustJSON(map[string]any{"jsonrpc": "2.0", "method": "notifications/initialized"}),
		mustJSON(map[string]any{"jsonrpc": "2.0", "id": "alive", "method": "ping"}),
	}

	var out bytes.Buffer
	Serve(strings.NewReader(strings.Join(messages, "\n")+"\n"), &out, CallTool)

	lines := strings.Split(strings.TrimSpace(out.String()), "\n")
	if len(lines) != 11 {
		t.Fatalf("expected 11 replies, got %d:\n%s", len(lines), out.String())
	}
	replies := make([]map[string]any, len(lines))
	for i, l := range lines {
		if err := json.Unmarshal([]byte(l), &replies[i]); err != nil {
			t.Fatalf("invalid reply JSON %d: %v", i, err)
		}
	}
	wantCodes := []int{-32700, -32600, -32600, -32600, -32600, -32600, -32601, -32602, -32602, -32602}
	for i, want := range wantCodes {
		errObj, ok := replies[i]["error"].(map[string]any)
		if !ok {
			t.Fatalf("reply %d missing error: %v", i, replies[i])
		}
		if int(errObj["code"].(float64)) != want {
			t.Fatalf("reply %d code=%v, want=%d", i, errObj["code"], want)
		}
		if replies[i]["jsonrpc"] != "2.0" {
			t.Fatalf("reply %d jsonrpc=%v", i, replies[i]["jsonrpc"])
		}
		if _, hasResult := replies[i]["result"]; hasResult {
			t.Fatalf("reply %d unexpectedly has result", i)
		}
	}
	if replies[0]["id"] != nil {
		t.Fatalf("expected nil id on parse error, got %v", replies[0]["id"])
	}
	if replies[6]["id"] != "unknown" {
		t.Fatalf("expected id=unknown, got %v", replies[6]["id"])
	}
	last := replies[len(replies)-1]
	if last["jsonrpc"] != "2.0" || last["id"] != "alive" || !reflect.DeepEqual(last["result"], map[string]any{}) {
		t.Fatalf("unexpected final ping reply: %v", last)
	}
}

func TestMCPInitializeDiscoverCallAndDistinguishErrors(t *testing.T) {
	var seenMu sync.Mutex
	var seen []map[string]any
	c := newTestClient(func(_ context.Context, name string, args any) (any, error) {
		seenMu.Lock()
		seen = append(seen, map[string]any{"name": name, "args": args})
		seenMu.Unlock()
		if m, ok := asMap(args); ok && m["query"] == "failure" {
			return nil, errors.New("backend unavailable")
		}
		return map[string]any{"supplied": args}, nil
	})
	defer c.close()

	c.send(map[string]any{
		"jsonrpc": "2.0",
		"id":      1,
		"method":  "initialize",
		"params": map[string]any{
			"protocolVersion": ProtocolVersion,
			"capabilities":    map[string]any{},
			"clientInfo":      map[string]any{"name": "test", "version": "1"},
		},
	})
	c.send(map[string]any{"jsonrpc": "2.0", "id": 2, "method": "tools/list"})
	initReplies := c.waitReplies(t, 2, time.Second)
	initRes := initReplies[0]["result"].(map[string]any)
	if initRes["protocolVersion"] != ProtocolVersion {
		t.Fatalf("unexpected protocolVersion: %v", initRes["protocolVersion"])
	}
	caps := initRes["capabilities"].(map[string]any)
	if caps["tools"] == nil {
		t.Fatal("missing tools capability")
	}
	toolsList := initReplies[1]["result"].(map[string]any)["tools"].([]any)
	found := map[string]bool{}
	for _, raw := range toolsList {
		tool := raw.(map[string]any)
		schema := tool["inputSchema"].(map[string]any)
		if schema["type"] != "object" {
			t.Fatalf("tool %v schema type=%v", tool["name"], schema["type"])
		}
		found[tool["name"].(string)] = true
	}
	if !found["web_search"] || !found["web_fetch"] {
		t.Fatalf("missing tools: %v", found)
	}

	c.send(makeCall("search", "web_search", map[string]any{"query": "synthetic"}))
	c.send(makeCall("fetch", "web_fetch", map[string]any{"urls": []any{"https://example.test"}, "mode": "full"}))
	c.send(makeCall("failed", "web_search", map[string]any{"query": "failure"}))
	all := c.waitReplies(t, 5, time.Second)

	findByID := func(id string) map[string]any {
		for _, r := range all {
			if r["id"] == id {
				return r
			}
		}
		t.Fatalf("reply %s not found", id)
		return nil
	}

	for _, id := range []string{"search", "fetch"} {
		r := findByID(id)
		if _, hasErr := r["error"]; hasErr {
			t.Fatalf("unexpected error in %s: %v", id, r)
		}
		res := r["result"].(map[string]any)
		content := res["content"].([]any)[0].(map[string]any)["text"].(string)
		var parsed any
		if err := json.Unmarshal([]byte(content), &parsed); err != nil {
			t.Fatalf("invalid content JSON: %v", err)
		}
		if !reflect.DeepEqual(parsed, res["structuredContent"]) {
			t.Fatalf("content mismatch for %s", id)
		}
	}

	failed := findByID("failed")
	if _, hasErr := failed["error"]; hasErr {
		t.Fatalf("execution error should not be JSON-RPC error: %v", failed)
	}
	fRes := failed["result"].(map[string]any)
	if fRes["isError"] != true {
		t.Fatalf("expected isError=true, got %v", fRes)
	}
	if !strings.Contains(fRes["content"].([]any)[0].(map[string]any)["text"].(string), "backend") {
		t.Fatalf("unexpected error text: %v", fRes)
	}
}

func TestToolCallsPropagateDeadlineAndCancellation(t *testing.T) {
	dir := t.TempDir()
	keyPath := filepath.Join(dir, "key")
	if err := os.WriteFile(keyPath, []byte("synthetic-key"), 0o600); err != nil {
		t.Fatal(err)
	}
	providers := make([]map[string]any, 0, len(allProviderIDs))
	for _, id := range allProviderIDs {
		var keyVal any
		if id == string(ProviderParallelSearch) {
			keyVal = keyPath
		}
		providers = append(providers, map[string]any{
			"id":         id,
			"kind":       id,
			"endpoint":   "https://example.test/retrieval",
			"apiKeyFile": keyVal,
		})
	}
	cfgBytes, _ := json.Marshal(map[string]any{
		"schemaVersion": 2,
		"providers":     providers,
		"routing": map[string]any{
			"generalFamilies": map[string]any{"parallel": 5, "brave": 1},
			"braveProviders":  map[string]any{"brave-llm-context": 2, "brave-web-search": 1},
		},
		"deadlinesMs": map[string]any{"search": 1000, "fetch": 1000},
		"retry":       map[string]any{"maxRetries": 1, "defaultWaitMs": 0},
	})
	cfgPath := filepath.Join(dir, "config.json")
	if err := os.WriteFile(cfgPath, cfgBytes, 0o600); err != nil {
		t.Fatal(err)
	}
	t.Setenv("WEB_RETRIEVAL_CONFIG", cfgPath)

	ctxCh := make(chan context.Context, 4)
	httpDo := func(ctx context.Context, _ *http.Request) (*http.Response, error) {
		ctxCh <- ctx
		<-ctx.Done()
		return nil, ctx.Err()
	}

	c := newTestClient(func(ctx context.Context, name string, args any) (any, error) {
		return CallToolWithHTTP(ctx, name, args, httpDo)
	})
	defer c.close()

	c.send(makeCall(1, "web_search", map[string]any{"query": "synthetic"}))
	firstCtx := <-ctxCh
	replies := c.waitReplies(t, 1, 3*time.Second)
	if firstCtx.Err() == nil {
		t.Fatal("expected first call context to be cancelled on deadline")
	}
	res := replies[0]["result"].(map[string]any)
	if res["isError"] != true {
		t.Fatalf("expected isError=true, got %v", res)
	}
	text := strings.ToLower(res["content"].([]any)[0].(map[string]any)["text"].(string))
	if !strings.Contains(text, "timeout") && !strings.Contains(text, "deadline") {
		t.Fatalf("expected timeout/deadline message, got %q", text)
	}

	c.send(makeCall(2, "web_search", map[string]any{"query": "synthetic"}))
	secondCtx := <-ctxCh
	c.send(map[string]any{
		"jsonrpc": "2.0",
		"method":  "notifications/cancelled",
		"params":  map[string]any{"requestId": 2},
	})
	select {
	case <-secondCtx.Done():
	case <-time.After(time.Second):
		t.Fatal("expected second call context to cancel")
	}
	time.Sleep(50 * time.Millisecond)
	snap := c.snapshot()
	if len(snap) != 1 || int(snap[0]["id"].(float64)) != 1 {
		t.Fatalf("expected only reply 1, got %v", snap)
	}
}

func TestCancellationTargetsOnlyMatchingCallAndSuppressesLateReplies(t *testing.T) {
	ctxCh := make(chan context.Context, 4)
	releasePending := make(chan struct{})
	releaseSecond := make(chan struct{})
	c := newTestClient(func(ctx context.Context, _ string, args any) (any, error) {
		ctxCh <- ctx
		if m, ok := asMap(args); ok && m["query"] == "pending" {
			<-releasePending
			return nil, errors.New("late failure")
		}
		<-releaseSecond
		return map[string]any{"ok": true}, nil
	})
	defer c.close()

	c.send(makeCall("pending", "web_search", map[string]any{"query": "pending"}))
	pendingCtx := <-ctxCh

	c.send(makeCall(2, "web_search", map[string]any{"query": "synthetic"}))
	secondCtx := <-ctxCh

	c.send(map[string]any{
		"jsonrpc": "2.0",
		"method":  "notifications/cancelled",
		"params":  map[string]any{"requestId": "absent"},
	})
	time.Sleep(20 * time.Millisecond)
	if pendingCtx.Err() != nil {
		t.Fatal("absent cancellation should not abort pending call")
	}

	c.send(map[string]any{
		"jsonrpc": "2.0",
		"method":  "notifications/cancelled",
		"params":  map[string]any{"requestId": "pending"},
	})
	select {
	case <-pendingCtx.Done():
	case <-time.After(time.Second):
		t.Fatal("pending call should be cancelled")
	}
	if secondCtx.Err() != nil {
		t.Fatal("second call context should not have been cancelled")
	}

	close(releaseSecond)
	c.waitReplies(t, 1, time.Second)
	close(releasePending)
	time.Sleep(30 * time.Millisecond)

	snap := c.snapshot()
	if len(snap) != 1 || int(snap[0]["id"].(float64)) != 2 {
		t.Fatalf("expected only reply 2, got %v", snap)
	}
}
