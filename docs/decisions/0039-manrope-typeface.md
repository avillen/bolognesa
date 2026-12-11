# 0039. Manrope typeface

Status: Implemented locally.

## Context

The interface used the system sans-serif stack, so every device drew titles and labels
differently. The television layout ([0035](0035-tv-remote-navigation.md)) is read from a
sofa, where a clean and open typeface matters more than elsewhere.

## Decision

Manrope is the typeface for titles and text. Its variable file (weights 200 to 800) is
served from `priv/static/fonts` as Latin and Latin Extended subsets, with `font-display:
swap` and a `unicode-range` per file, next to its OFL licence. Nothing is requested from a
font service at run time. `--font-sans` in `assets/css/app.css` lists Manrope first and
the system stack as fallback, so the body, Tailwind's `font-sans` and the components
inherit it; stylesheets do not set a `font-family` of their own.

Titles of 32px or more on the scale use weight 700 and a letter spacing of -0.035em
(`--tracking-title`); the 24px step uses -0.02em (`--tracking-subtitle`). Text is 400, with
500 or 600 for labels and buttons. Sizes, colours and layout are not part of this decision.

## Consequences

The first visit downloads about 40 kB of font files; until they arrive, the system stack
shows and the text may shift once (`swap`). Scripts outside the two subsets, such as
Cyrillic or Greek, fall back to the system stack.
