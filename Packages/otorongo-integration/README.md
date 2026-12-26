# otorongo-integration

Tests only: AppKit apps under a headless WindowServer, each a separate
process, driven with virtual input and checked on the WindowServer's capture.
See [docs/overview/architecture.md §6.1](../../docs/overview/architecture.md) and
[docs/frameworks/overview.md §4.4](../../docs/frameworks/overview.md). It needs the `otorongo-windowserver`
package built first (`tools/dev` builds in that order); without it the tests
skip and say so.
