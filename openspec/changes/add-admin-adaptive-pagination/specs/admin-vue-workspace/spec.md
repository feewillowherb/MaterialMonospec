## ADDED Requirements

### Requirement: Admin business lists adapt page size to available height

The Admin project lists for Urban and Recycle, weighing records, weighing approval, checkpoint passages, and finished-product passages SHALL default to adaptive pagination. The pagination control SHALL display the current adaptive page size and offer fixed options of 20, 50, and 100 rows per page.

#### Scenario: Available height changes in adaptive mode

- **WHEN** the available table viewport height changes while adaptive pagination is active
- **THEN** the page size SHALL be recalculated based on the available height and ordinary data row height
- **AND** when the page size changes after initial layout, the new page SHALL contain the former page's first record if it remains in the result set
- **AND** the list SHALL retain the applied filters and keep the pager available

#### Scenario: Operator uses a fixed page size

- **WHEN** the operator selects 20, 50, or 100 rows per page
- **THEN** the list SHALL return to page one and retain that size across height changes and reloads
- **AND** selecting adaptive pagination again SHALL return to page one and resume height-based sizing

#### Scenario: Empty result or expanded project details

- **WHEN** the result is empty or the operator expands project details
- **THEN** the adaptive page size SHALL stay positive and SHALL exclude expanded details from ordinary row-height measurement
- **AND** the table SHALL continue to support internal scrolling for content that exceeds the viewport

#### Scenario: Project row shows a last online timestamp

- **WHEN** an Urban or Recycle project row has a last online timestamp
- **THEN** the project list SHALL show the full date and time through seconds on one line, including when a narrower column width was saved previously
- **AND** long project names SHALL remain available on hover
