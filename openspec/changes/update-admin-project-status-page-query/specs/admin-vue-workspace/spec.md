## MODIFIED Requirements

### Requirement: Authenticated Admin BFF endpoints for session, project status summary, logs, and OTA

`UrbanManagement.Admin` SHALL expose authenticated BFF endpoints under `/api/session`, `/api/admin/projects/status-summary`, `/api/admin/client-logs/**`, and `/api/admin/client-ota/**` protected by `UrbanAdmin.Session`. The project status endpoint SHALL return product-scoped project rows with IPC and LPR summaries, the filtered total, and product-wide counts.

#### Scenario: Load either project management page

- **WHEN** an operator opens the Urban or Recycle project management page
- **THEN** the page SHALL issue one list request for that product and the current page capacity
- **AND** the response SHALL include project metadata, IPC and LPR counts and per-IPC details, and full-catalog toolbar counts
- **AND** projects without a device summary and completed projects remain available under their respective filters.

#### Scenario: A project is present under more than one product

- **WHEN** the same source project has Urban and Recycle records
- **THEN** each list SHALL report the status for its own product and maintain the Admin catalog replacement rule for Urban V2
- **AND** device summaries SHALL match the source project ID first and the stored project ID second
- **AND** the device aggregation SHALL exclude non-LPR devices from the LPR summary.

#### Scenario: Search or page through a large project catalog

- **WHEN** the operator selects a status or searches by project name, access code, or contractor
- **THEN** the response SHALL apply the filters before paging and expose the filtered total
- **AND** matching projects beyond the first 1000 SHALL remain selectable and viewable
- **AND** toolbar counts SHALL continue to use the full product scope.

### Requirement: Admin list initialization avoids duplicate adaptive pagination requests

Urban projects, Recycle projects, weighing records, weighing approval, checkpoint passages, and finished-product passages SHALL use the first measurable table capacity for the initial adaptive list request. Loading rows into a table with unchanged viewport capacity SHALL NOT trigger an additional list request.

#### Scenario: Open an adaptive list with an existing valid page and filters

- **WHEN** an operator opens an adaptive server-paginated list at a valid page with filters in the URL
- **THEN** the view SHALL send one initial list request with the measured capacity, URL filters, and corresponding offset
- **AND** loading the initial result SHALL preserve the requested page.

#### Scenario: Resize a visible adaptive list

- **WHEN** a viewport resize changes the adaptive capacity after initial layout
- **THEN** the view SHALL issue one request for the new capacity and keep the applied filters
- **AND** the new page SHALL contain the prior page's first record if it remains in the result set.

#### Scenario: Open a list with a fixed page size

- **WHEN** an operator opens a server-paginated list with a fixed size of 20, 50, or 100
- **THEN** the view SHALL load the requested page directly and viewport measurement SHALL NOT trigger a further list request.

