## Decisions

The shared weighing window exposes optional version text. Urban and Recycle populate it from the version metadata of their own assemblies when the window is created. Other consumers can leave it empty. The title bar remains visible when the device status row is collapsed.

The executable's informational version is the source for the displayed label and for the standalone installers. Use the previous standalone installer versions as the default versions of the two projects. Urban OTA publishing already overrides the build version with its package version.
