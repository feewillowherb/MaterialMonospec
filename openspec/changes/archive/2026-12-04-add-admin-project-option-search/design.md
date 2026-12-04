## Design

Expose a read-only Admin project-options query returning project ID, display name, access code, and contractor name. Filter the Urban catalog and apply its 5001/5002 replacement rule before limiting results. The database handles keyword matching, stable ordering, projection, and the result limit. The options path does not call device-status services.

Fetch a small initial set when the dropdown opens and debounce typed searches. Cache successful results briefly in memory by search text and reuse concurrent requests. Ignore stale responses after the dropdown closes or obtains a newer query. Keep the selected project name and URL filter contract so copied links still apply filters before the dropdown is opened.
