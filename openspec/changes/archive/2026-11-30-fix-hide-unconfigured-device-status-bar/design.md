## Context

The main client and the shared tracker have separate status update paths but render the same weighing-window footer.

## Decisions

Use the shared catalog to select visible indicators from saved settings. The footer uses the visible collection count, so loading settings and removing all devices do not leave an empty row.

The scale is required. The catalog checks for a saved scale configuration, while the hardware and settings form can still read their existing fallback defaults. Newly seeded settings leave the scale configuration empty until saved. Existing persisted configurations are used as saved, including those using the default serial parameters.

The Urban server-facing status snapshot continues to include the existing device set.
