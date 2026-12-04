## ADDED Requirements

### Requirement: Admin list initialization avoids duplicate adaptive pagination requests

Weighing records, weighing approval, checkpoint passages, and finished-product passages SHALL use the first measurable table capacity for the initial adaptive list request. Loading rows into a table with unchanged viewport capacity SHALL NOT trigger an additional list request.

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

#### Scenario: Change the pagination of either project list

- **WHEN** an operator resizes, changes page, or switches page-size mode on the Urban or Recycle project list after it has loaded
- **THEN** the view SHALL paginate the loaded project rows in memory without fetching the project list or status summary again.
