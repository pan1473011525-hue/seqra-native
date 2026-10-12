# Init

Create or refresh project design context when requested. Missing PRODUCT.md or
DESIGN.md does not make init a prerequisite for unrelated interface work.

Read existing context at the project root, `.agents/context/`, or `docs/`, plus the
source or tokens needed to resolve gaps. Preserve established decisions and edit
only the requested context. Use known user requirements directly; ask about material
strategic uncertainty rather than imposing an interview or confirmation count.

PRODUCT.md records purpose, users, brand character, anti-references, design principles,
and accessibility needs. Keep its `## Register` value as bare `brand` or `product`
for loader compatibility. Separate facts from assumptions and avoid inventing brand
requirements. Merge authorized updates instead of replacing unrelated content.

DESIGN.md describes the actual visual system. Use [document.md](document.md) when
creating or refreshing it; this is optional unless included in the request.

Configure live mode only when requested or necessary for the current live task.
Use [live.md](live.md) for its configuration schema and CSP handling. Preserve
existing configuration and the explicit consent boundary for CSP source changes.
Do not modify CSP or install live hooks as a side effect of documenting the product.

Summarize what changed and any remaining material uncertainty. If context gathering
supported an implementation request, continue that request without another setup loop.
