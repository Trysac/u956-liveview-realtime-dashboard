# The browser acknowledges each frame

Status: accepted
Date: 2026-12-26

## Context

The package had the hub but no LiveView, although its name promised one. A LiveView that acknowledges a frame when it
receives it protects nothing: the frames pile up later, between the server and a slow browser.

## Decision

The acknowledgement comes from the browser, after it paints, through a LiveView hook. LiveView is a dependency of the
package, and the hook is a file without dependencies that the assets of the application import.

## Consequences

- Each frame costs one small message back.
- An application must register the hook. Without it the dashboard stops after `max_inflight` frames, which is visible at
  once instead of failing under load.
