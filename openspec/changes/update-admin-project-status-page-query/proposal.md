## Why

The Urban and Recycle project pages fetch up to 1000 projects and a separate device status dictionary. This duplicates live connection reads and leaves projects beyond the client-side limit outside search and counts.

## What Changes

- Return merged project rows, the filtered total, and product-wide status counts from the authenticated Admin project status endpoint.
- Apply search, status filters, sort, and pagination before returning rows.
- Use the measured capacity for the first adaptive request on both views.

## Capabilities

### Modified Capabilities

- `admin-vue-workspace` defines server-paginated project management for Urban and Recycle.

## Impact

UrbanManagement Admin UI, its project status endpoint, and Core catalog querying. Other consumers retain the existing government project API. No schema or Gateway changes are needed.
