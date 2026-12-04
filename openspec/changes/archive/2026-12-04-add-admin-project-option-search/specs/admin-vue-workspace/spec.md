## ADDED Requirements

### Requirement: Admin record lists load project filter options on demand

The weighing records, weighing approval, checkpoint passage, and finished-product passage lists SHALL load the record list independently of project options. The project filter SHALL request a bounded set of options from the authenticated Urban project catalog only when used.

#### Scenario: Open a record list with a project filter in its URL

- **WHEN** the operator opens a record list from a URL containing a project name
- **THEN** the list SHALL apply that project filter and display its value without fetching project options before the dropdown opens.

#### Scenario: Search the project filter

- **WHEN** the operator opens the dropdown or enters search text
- **THEN** the control SHALL display a bounded result ordered consistently and support matching by project name, access code, and contractor
- **AND** only the current search response may update the visible options
- **AND** repeated recent searches within the same Admin session SHALL reuse the available result or pending request.

#### Scenario: Keep project options distinct from project management

- **WHEN** the Admin project-options endpoint serves a request
- **THEN** it SHALL return only fields used by the project dropdown, honor the Urban catalog scope and current project replacement rule, and avoid loading live device status.
