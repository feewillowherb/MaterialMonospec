## Why

Urban Admin passage lists read and embed original photos even though the tables already load photos independently by URL. This increases list response time and size, especially for finished-product records.

## What Changes

- Make both passage list endpoints return up to two photo URLs per row using batched attachment metadata, matching the weighing list approach.
- Remove the legacy inline Base64 fields from the passage list DTO.
- Preserve filters, paging, contractor names, inline previews, and government sync behavior.

## Capabilities

### Modified Capabilities

- `urban-passage-um-list-ui` documents the passage list photo response and its use by the existing inline photo column.

## Impact

UrbanManagement Admin list APIs and Core DTOs. Existing attachment URLs and the government sync file-reading path remain available. No database migration is needed.
