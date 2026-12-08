---
sidebar_position: 2
title: How It Works
---

# How It Works

Using the Identity Resolver is a three-step process:

1. **Set up your identifier scheme** — Define what kinds of identifiers your resolver handles.
2. **Register links** — Associate identifiers with information about them.
3. **Resolve identifiers** — Look up an identifier and get directed to the right information.

Let's walk through each step.

## Step 1: Set up your identifier scheme

As the registry operator, before you can register links,
you need to tell the resolver what kinds of identifiers it should recognise.
You do this by creating a **namespace** with **identifier types** and optional **qualifiers**.

A namespace groups related identifier types under a single scheme.
An identifier type is the primary thing you are identifying.
A qualifier adds specificity — like a batch number that narrows down a product.

Here is how the `acme` scheme might be structured:

| Concept | Example | Purpose |
|---------|---------|---------|
| Namespace | `acme` | Groups all Acme identifier types together |
| Identifier type | `product` | The primary identifier (e.g. a product code) |
| Qualifier | `batch` | Adds specificity (e.g. a batch code) |

With this scheme registered, the resolver knows how to parse a path like:

```
/acme/product/12345/batch/A1B2C3
```

It reads this as: "product `12345` in the `acme` scheme, qualified by batch `A1B2C3`."

```mermaid
flowchart LR
    A[Define namespace] --> B[Add identifier types]
    B --> C[Add qualifiers]
    C --> D[Scheme ready]
```

Each identifier type and qualifier includes a validation pattern (a regular expression)
so the resolver can check that incoming identifiers are well-formed
before attempting to resolve them.

:::info Validation rejects invalid identifiers
If an incoming identifier does not match the regular expression pattern
defined for its identifier type or qualifier,
the resolver rejects the request before it ever reaches the link lookup stage.
This protects against malformed paths and keeps resolution fast.
:::

See the [Developer Guide](../developer-guide/) for the API endpoints
used to create namespaces, identifier types, and qualifiers.

## Step 2: Register links

Once your identifier scheme is set up,
registered members can start registering links against specific identifiers.

A **link registration** associates an identifier
with one or more **responses**.
Each response represents a link to some piece of information —
a sustainability report, a product datasheet, a certification page —
and is described by:

- **Link type** — What kind of information this is (e.g. `acme:sustainabilityInfo`)
- **Target URL** — Where the information lives (e.g. `https://example.com/sustainability-report`)
- **Language** — BCP 47 tags the variant serves, via `hreflang[]` (e.g. `["en", "en-AU"]`)
- **Context** — A regional or situational qualifier (e.g. `au` for Australia)
- **MIME type** — Any well-formed RFC 6838 media type (e.g. `text/html`, `application/vnd.acme.sbom+json`)

A variant can also carry optional metadata: `public` (the URL is safe to publish in a public directory), `rel` (additional link relation types beyond the primary `linkType`), `accessRole` (UNTP variant-based-disclosure roles), `encryptionMethod`, and `method`. The full list lives in the [Developer Guide](../developer-guide/#variant-fields).

You can register multiple responses for the same identifier,
covering different link types, languages, formats, and contexts.
This is what makes the resolver powerful:
the same product identifier can point to different information
depending on what the user asks for.

```mermaid
flowchart LR
    A[Submit registration] --> B[Validate identifiers]
    B --> C[Build linkset]
    C --> D[Store]
```

For example, you might register the following responses for product `12345`:

| Link type | Language | Context | Target URL |
|-----------|----------|---------|------------|
| `acme:sustainabilityInfo` | `en` | `au` | `https://example.com/sustainability-report` |
| `acme:productDatasheet` | `en` | `au` | `https://example.com/product-datasheet` |
| `acme:certificationInfo` | `en` | `au` | `https://example.com/certification` |

See the [Developer Guide](../developer-guide/) for the full registration API reference.

## Step 3: Resolve identifiers

This is the end-user flow — the moment an anonymous user or authorised user
encounters an identifier and wants to know more about it.

Resolution can happen in two ways:

1. **Redirect** — The user requests a specific link type,
   and the resolver redirects them to the matching target URL.
2. **Linkset** — The user requests all links (using `linkType=all`),
   and the resolver returns a structured JSON document
   listing every available link for that identifier.

A resolution request looks like this:

```
https://your-resolver.example.com/api/v4/acme/product/12345/batch/A1B2C3?linkType=acme:sustainabilityInfo
```

The resolver parses the path, looks up the registered links,
and either redirects the user or returns a linkset.

```mermaid
flowchart LR
    A[User has identifier] --> B[Construct resolver URL]
    B --> C[Resolver looks up links]
    C --> D{Redirect or linkset}
```

See the [Developer Guide](../developer-guide/) for the resolution API reference.

### Resolver discovery

How does a client know which resolver to use for a given identifier?
The IDR exposes a **resolver description file** at:

```
/.well-known/resolver
```

This endpoint returns metadata about the resolver —
its name, root URL, supported identifier schemes, and supported link type vocabularies.
Clients and ecosystem registries can use this
to discover what a resolver supports
without making any resolution requests.
See the [Developer Guide](../developer-guide/) for the resolver description endpoint details.

### Link types

Link types describe the nature of the information a link points to.
They follow a `prefix:key` format — for example, `gs1:certificationInfo` or `untp:traceabilityEvent`.

Link types come from controlled vocabularies.
The resolver supports two built-in vocabulary prefixes: `gs1` (GS1 Digital Link vocabulary)
and `untp` (UN Transparency Protocol vocabulary).
When a link is registered, the resolver validates the link type
against the vocabulary for the namespace's configured prefix.
A link type that does not exist in the relevant vocabulary will be rejected at registration time.

The resolver exposes a vocabulary endpoint at `/voc/?show=linktypes`
where clients can discover all available link types
and their descriptions.

## How the resolver picks the right response

When a user resolves an identifier with a specific link type,
the resolver needs to choose the single best response to return.
Since the same link type might have variants registered with different
languages, mime types, and publisher contexts,
the resolver follows a precedence chain to find the most specific match.

### Access roles are applied first

A link can be tagged for certain audiences with `accessRole`,
for example `untp:accessRole#Auditor`.
When a request includes `?accessRole=`,
the resolver first leaves out the links that are tagged only for other roles.
Links without an `accessRole` are for everyone, so they always stay.

Everything else on this page then works with the links that are left.
This is true for redirects and for linksets.
When a request does not include `?accessRole=`, no links are left out.

The default link is not chosen again after this step.
If the default link is tagged only for other roles,
a request with `?accessRole=` and no link type gets a `404 Not Found` response,
even when other links are left.
A default link without an `accessRole` avoids this.

:::warning Access roles do not protect links
The person making the request chooses the role, and the resolver does not check it.
Access roles help people find the right link. They are not access control.
If the information is sensitive, protect it where it is stored,
for example with a login or encryption.
:::

Access roles follow the UNTP
[variant-based disclosure](https://untp.unece.org/docs/design-patterns/VariantBasedDisclosure) design pattern.

### A scenario

Imagine a consumer in Australia scans a product code on their phone.
Their phone's language is set to Australian English (the browser sends
`Accept-Language: en-AU`),
and they ask for `acme:sustainabilityInfo`.
The scanning app wants HTML (`Accept: text/html`).

The resolver has **two distinct branches** depending on whether
a link type was provided in the request:

**When a link type is provided** (as in this scenario),
the resolver works through steps 1-5, progressively relaxing specificity:

1. First, it looks for a variant matching the exact link type
   (`acme:sustainabilityInfo`), whose `hreflang[]` contains `en-AU`,
   and whose `mimeType` matches the requested MIME.
   If it finds one, it returns it. Done.

2. If no exact MIME match exists for any en-AU variant, it returns the
   first en-AU variant flagged `defaultMimeType: true`. The flag scope is
   per (link type + context) at registration time, so a link type can
   have multiple flagged variants (one per context). The cascade picks
   the first language-matching one it finds; the variant's context
   itself is not consulted because the request carries no context signal.

3. If no en-AU variant carries `defaultMimeType: true` either, it returns
   any en-AU variant (ignoring MIME).

4. If no variant matches the requested language at all, the cascade
   gives up on the client's preferences and returns the variant flagged
   `defaultContext: true` for the link type. This is the publisher's
   pre-declared canonical default.

5. As a belt-and-braces fallback (which registration enforcement should
   make unreachable), it returns any variant matching the link type.

If none of steps 1-5 produce a match,
the resolver returns no result.
It does **not** fall through to the default link type —
the user asked for a specific link type and it was not found.

**When no link type is provided**,
the resolver skips steps 1-5 entirely and goes straight to step 6:

6. It returns whichever response is marked as the **default link type**.

### Hreflang membership

A variant matches the request when **any** of the client's preferred
BCP 47 tags (parsed from `Accept-Language` in q-weight order) appears
in the variant's `hreflang[]` array. Matching is case-insensitive on
both sides per RFC 4647 §2.1, but the resolver does not perform BCP 47
lookup fallback (e.g. `en-GB` does not match a variant tagged `en`).

### `defaultContext` is a fallback, not a filter

The cascade's first three tiers honour the client's expressed preferences
(language, MIME). `defaultContext` is consulted only at tier 4, once
those preferences have been exhausted. Setting `defaultContext: true`
on a variant declares "use me when nothing else matches"; it does not
gate matching at the front of the cascade.

### Precedence table

| Priority | Match criteria |
|----------|---------------|
| 1 | linkType + hreflang match + mimeType match |
| 2 | linkType + hreflang match + variant flagged `defaultMimeType: true` |
| 3 | linkType + hreflang match |
| 4 | linkType + `defaultContext` |
| 5 | linkType |
| 6 | `defaultLinkType` |

### What the resolver does not consider

The resolver never looks at a link's `encryptionMethod` when it chooses a response.
It looks at `accessRole` only when the request includes `?accessRole=`.

This applies to every step above, including the default link type.
So the default link can send people to an encrypted file they cannot read.
See [Choosing a good default](#choosing-a-good-default).

:::tip Two branches, not one chain
Steps 1-5 and step 6 are **separate branches**, not a single fallback chain.
If a user requests a specific link type and no response matches (steps 1-5),
the resolver returns no result — it does not fall through to the default link type.
Step 6 only applies when no link type is specified at all.
:::

The implication is straightforward:
the more specific your registrations, the more targeted the responses.
If you register responses for specific language and context combinations,
users in those regions get exactly the right content.
Within the link-type branch (steps 1-5),
fallback ensures that users get the best available match
even when a perfect one is not available.
And when no link type is specified at all,
the default link type (step 6) ensures the user still gets a useful response.

## Default flags

Each response can carry up to four default flags.
These flags tell the resolver
"if nothing more specific matches, use this response."

| Default flag | Scope | Meaning |
|--------------|-------|---------|
| `defaultLinkType` | Entire registration | Returned when no link type is specified at all (separate branch from the linkType cascade) |
| `defaultContext` | Per link type | The publisher's canonical fallback for a link type. Returned by tier 4 when no variant matches the requested language. |
| `defaultMimeType` | Per link type + context (registration only) | Registration enforces uniqueness within each (link type, context) group, so a link type can carry multiple flagged variants. At resolution time the cascade does not consult context; tier 2 simply returns the first language-matching variant whose flag is set. |

:::warning Only one default per scope
Only one response can hold each default flag within its scope.
When you register a new response with a default flag set to `true`,
the system automatically clears that flag
on any existing response in the same scope.
This means the most recently registered default always wins —
you do not need to manually unset previous defaults.
:::

### When no link is flagged

If no active link in a scope has the default flag,
the resolver gives the flag to the first active link in that scope.
It does this when links are registered and when a link is updated or deleted.
Inactive links never hold a default flag.

This means an identifier with at least one active link always has a default,
even if you did not choose it.

### Choosing a good default

- Register a public link for the identifier, such as a product page, and set `defaultLinkType: true` on it.
  Public here means not encrypted and without an `accessRole`.
- Do not set `defaultLinkType: true` on an encrypted link.
- Do not leave the flag unset on every link.
  The first active link becomes the default, and it might be an encrypted one.

### Why defaults matter

Defaults matter because they guarantee
that resolution always produces a result.
Even if a user resolves an identifier with no preferences at all —
no link type, no language, no context —
the resolver can still return the default link type response.

See the [Developer Guide](../developer-guide/) for how to set default flags via the registration API.

## GS1 Digital Link example

While the examples above use the invented `acme` scheme,
the IDR works with real-world identifier schemes too.
A common one is GS1 Digital Link,
which turns product barcodes (GTINs) into resolvable web addresses.

A registry operator managing GS1 identifiers would set up a `gs1` namespace
with `gtin` as an identifier type and `lot` as a qualifier.
GS1 uses numeric codes called application identifiers for the URL structure —
`01` for GTIN and `10` for lot — so a resolution request might look like:

```
https://your-resolver.example.com/api/v4/gs1/01/09359502000010/10/ABC123?linkType=gs1:certificationInfo
```

Here, `01` is the GS1 application identifier for GTIN (`gtin`),
`09359502000010` is the product code,
`10` is the application identifier for lot,
and `ABC123` is the lot number.
The resolver handles GS1 application identifiers
just like any other identifier scheme —
the only difference is the namespace and identifier type definitions.
