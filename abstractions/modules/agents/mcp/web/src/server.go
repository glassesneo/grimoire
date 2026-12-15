package main

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"strings"
	"sync"
	"time"
)

var mcpTools = []map[string]any{
	{
		"name":        "web_search",
		"description": "Search the public web. General search chooses between Parallel and Brave by the configured weights, skips providers without a credential, and does not replace a successful empty result. Discovery search uses Exa.",
		"inputSchema": map[string]any{
			"type":                 "object",
			"additionalProperties": false,
			"properties": map[string]any{
				"query":          map[string]any{"type": "string"},
				"objective":      map[string]any{"type": "string"},
				"intent":         map[string]any{"type": "string", "enum": []string{"auto", "general", "discovery"}},
				"freshness":      map[string]any{"type": "string", "enum": []string{"day", "week", "month", "year"}},
				"includeDomains": map[string]any{"type": "array", "items": map[string]any{"type": "string"}},
				"excludeDomains": map[string]any{"type": "array", "items": map[string]any{"type": "string"}},
				"maxResults":     map[string]any{"type": "integer", "minimum": 1, "maximum": 20},
			},
			"required": []string{"query"},
		},
	},
	{
		"name":        "web_fetch",
		"description": "Fetch public URLs. Relevant text uses Parallel and a full page uses Exa. Results keep input order, per-URL errors, and the shared character budget. The modes do not fall back to each other.",
		"inputSchema": map[string]any{
			"type":                 "object",
			"additionalProperties": false,
			"properties": map[string]any{
				"urls":          map[string]any{"type": "array", "items": map[string]any{"type": "string"}, "minItems": 1, "maxItems": 20},
				"objective":     map[string]any{"type": "string"},
				"mode":          map[string]any{"type": "string", "enum": []string{"relevant", "full"}},
				"maxCharsTotal": map[string]any{"type": "integer"},
			},
			"required": []string{"urls"},
		},
	},
}

type ToolExecutor func(ctx context.Context, name string, args any) (any, error)

func CallToolWithHTTP(ctx context.Context, name string, args any, httpDo HTTPDoFunc) (any, error) {
	path := os.Getenv("WEB_RETRIEVAL_CONFIG")
	if path == "" {
		return nil, errors.New("WEB_RETRIEVAL_CONFIG is required")
	}
	cfg, err := LoadRuntimeConfig(ctx, path)
	if err != nil {
		return nil, err
	}
	if name == "web_search" {
		req, err := ParseWebSearchInput(args)
		if err != nil {
			return nil, err
		}
		deps := DefaultSearchRouterDeps()
		if httpDo != nil {
			deps.HTTPDo = httpDo
		}
		return NewSearchRouter(deps).Search(ctx, cfg, req)
	}
	if name == "web_fetch" {
		req, err := ParseWebFetchInput(args)
		if err != nil {
			return nil, err
		}
		client := &http.Client{}
		doFn := httpDo
		if doFn == nil {
			doFn = func(ctx context.Context, r *http.Request) (*http.Response, error) {
				return client.Do(r.WithContext(ctx))
			}
		}
		return RouteWebFetch(ctx, req, cfg, FetchRouterDeps{
			HTTPDo: doFn,
			Now:    func() int64 { return time.Now().UnixMilli() },
			ReadTextFile: func(ctx context.Context, file string) (string, error) {
				if err := ctx.Err(); err != nil {
					return "", err
				}
				b, err := os.ReadFile(file)
				if err != nil {
					return "", err
				}
				return string(b), nil
			},
			Sleep: DefaultSleep,
		})
	}
	return nil, fmt.Errorf("Unknown tool %s", name)
}

func CallTool(ctx context.Context, name string, args any) (any, error) {
	return CallToolWithHTTP(ctx, name, args, nil)
}

type rpcIDKey struct {
	isStr bool
	str   string
	num   int64
}

func parseRPCID(v any) (any, rpcIDKey, bool) {
	if s, ok := v.(string); ok {
		return s, rpcIDKey{isStr: true, str: s}, true
	}
	if n, ok := asInt(v); ok {
		return n, rpcIDKey{isStr: false, num: int64(n)}, true
	}
	return nil, rpcIDKey{}, false
}

func Serve(input io.Reader, output io.Writer, execute ToolExecutor) {
	if execute == nil {
		execute = CallTool
	}
	var outMu sync.Mutex
	send := func(msg any) {
		b, err := json.Marshal(msg)
		if err != nil {
			return
		}
		b = append(b, '\n')
		outMu.Lock()
		_, _ = output.Write(b)
		outMu.Unlock()
	}
	reply := func(id any, result any) {
		send(map[string]any{
			"jsonrpc": "2.0",
			"id":      id,
			"result":  result,
		})
	}
	fail := func(id any, code int, message string) {
		send(map[string]any{
			"jsonrpc": "2.0",
			"id":      id,
			"error": map[string]any{
				"code":    code,
				"message": message,
			},
		})
	}

	var runMu sync.Mutex
	running := map[rpcIDKey]context.CancelFunc{}
	var wg sync.WaitGroup

	cancelAll := func() {
		runMu.Lock()
		for k, cancel := range running {
			cancel()
			delete(running, k)
		}
		runMu.Unlock()
	}

	reader := bufio.NewReader(input)
	for {
		line, readErr := reader.ReadString('\n')
		if readErr != nil && len(line) == 0 {
			break
		}
		line = strings.TrimRight(line, "\r\n")
		if line == "" && readErr != nil {
			break
		}

		msgAny, err := decodeJSONUseNumber([]byte(line))
		if err != nil {
			fail(nil, -32700, "Parse error")
			if readErr != nil {
				break
			}
			continue
		}
		msg, isObj := asMap(msgAny)
		rawID, hasID := msg["id"]
		validID, idKey, idOK := parseRPCID(rawID)
		ver, _ := msg["jsonrpc"].(string)
		method, hasMethod := msg["method"].(string)
		if !isObj || ver != "2.0" || !hasMethod || (hasID && !idOK) {
			var errID any
			if isObj && hasID && idOK {
				errID = validID
			}
			fail(errID, -32600, "Invalid request")
			if readErr != nil {
				break
			}
			continue
		}

		rawParams, hasParams := msg["params"]
		if !hasID {
			if method == "notifications/cancelled" {
				if params, ok := asMap(rawParams); ok {
					if _, reqKey, ok := parseRPCID(params["requestId"]); ok {
						runMu.Lock()
						if cancel, exists := running[reqKey]; exists {
							cancel()
						}
						runMu.Unlock()
					}
				}
			}
			if readErr != nil {
				break
			}
			continue
		}

		var params map[string]any
		if hasParams {
			var ok bool
			params, ok = asMap(rawParams)
			if !ok {
				fail(validID, -32602, "Invalid params")
				if readErr != nil {
					break
				}
				continue
			}
		}

		runMu.Lock()
		_, inUse := running[idKey]
		runMu.Unlock()
		if inUse {
			fail(validID, -32600, "Request ID already in use")
			if readErr != nil {
				break
			}
			continue
		}

		switch method {
		case "initialize":
			if !hasParams {
				fail(validID, -32602, "Invalid initialize params")
				break
			}
			_, okVer := params["protocolVersion"].(string)
			_, okCaps := asMap(params["capabilities"])
			clientInfo, okClient := asMap(params["clientInfo"])
			_, okCName := clientInfo["name"].(string)
			_, okCVer := clientInfo["version"].(string)
			if !okVer || !okCaps || !okClient || !okCName || !okCVer {
				fail(validID, -32602, "Invalid initialize params")
				break
			}
			reply(validID, map[string]any{
				"protocolVersion": ProtocolVersion,
				"capabilities":    map[string]any{"tools": map[string]any{}},
				"serverInfo":      map[string]any{"name": "web", "version": "1"},
			})
		case "ping":
			reply(validID, map[string]any{})
		case "tools/list":
			reply(validID, map[string]any{"tools": mcpTools})
		case "tools/call":
			toolName, _ := params["name"].(string)
			if !hasParams || (toolName != "web_search" && toolName != "web_fetch") {
				fail(validID, -32602, "Unknown or missing tool name")
				break
			}
			args, hasArgs := params["arguments"]
			if !hasArgs {
				args = map[string]any{}
			}
			var parseErr error
			if toolName == "web_search" {
				_, parseErr = ParseWebSearchInput(args)
			} else {
				_, parseErr = ParseWebFetchInput(args)
			}
			if parseErr != nil {
				fail(validID, -32602, "Invalid tool arguments")
				break
			}
			ctx, cancel := context.WithCancel(context.Background())
			runMu.Lock()
			running[idKey] = cancel
			runMu.Unlock()
			wg.Add(1)
			go func(reqID any, key rpcIDKey, tName string, tArgs any, callCtx context.Context, callCancel context.CancelFunc) {
				defer wg.Done()
				defer func() {
					callCancel()
					runMu.Lock()
					delete(running, key)
					runMu.Unlock()
				}()
				resCh := make(chan struct {
					val any
					err error
				}, 1)
				go func() {
					val, execErr := execute(callCtx, tName, tArgs)
					resCh <- struct {
						val any
						err error
					}{val: val, err: execErr}
				}()
				select {
				case <-callCtx.Done():
					return
				case r := <-resCh:
					if callCtx.Err() != nil {
						return
					}
					if r.err != nil {
						reply(reqID, map[string]any{
							"content": []map[string]any{{"type": "text", "text": r.err.Error()}},
							"isError": true,
						})
						return
					}
					textBytes, _ := json.Marshal(r.val)
					reply(reqID, map[string]any{
						"content":           []map[string]any{{"type": "text", "text": string(textBytes)}},
						"structuredContent": r.val,
					})
				}
			}(validID, idKey, toolName, args, ctx, cancel)
		default:
			fail(validID, -32601, "Method not found")
		}

		if readErr != nil {
			break
		}
	}

	cancelAll()
	wg.Wait()
}

func main() {
	Serve(os.Stdin, os.Stdout, CallTool)
}
