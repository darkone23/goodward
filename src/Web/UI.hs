{-# LANGUAGE OverloadedStrings #-}

{- | The shared interface pieces: the small design system the tool pages are
built from.

The pages are server-rendered with Lucid. Rather than repeating the same
tailwind utility strings in each view, the common patterns live here and
pair with the @gw-*@ classes in @assets/app.css@. The vocabulary is
deliberately small: page headers, sections, cards and panels, buttons,
badges, and tool tiles. A view that needs one of these should use it from
here, so spacing, focus rings, border colours and headings stay consistent.
-}
module Web.UI (
    attr,
    hx,
    viewLinkAttrs,
    card,
    panel,
    panelHead,
    pageHead,
    sectionTitle,
    sectionSubtitle,
    badge,
    badgeAccent,
    badgeGood,
    badgeMuted,
    btnPrimaryClass,
    btnSecondaryClass,
    btnGhostClass,
    btnDangerClass,
    btnSmallClass,
    btnPrimary,
    btnSecondary,
    btnGhost,
    btnDanger,
    toolCard,
) where

import Data.Text (Text)
import Lucid
import Lucid.Base (makeAttributes)

-- | An htmx attribute.
hx :: Text -> Text -> Attributes
hx name = makeAttributes ("hx-" <> name)

-- | A plain HTML attribute whose name is given as text.
attr :: Text -> Text -> Attributes
attr = makeAttributes

{- | A link that asks htmx to swap the view into @#view@ and update the
address, the way the site's navigation works. Views are still normal links
on a direct visit.
-}
viewLinkAttrs :: Text -> [Attributes]
viewLinkAttrs href =
    [ href_ href
    , hx "get" href
    , hx "target" "#view"
    , hx "push-url" "true"
    ]

-- | A white surface with the standard border, radius and shadow.
card :: Html () -> Html ()
card = div_ [class_ "gw-card"]

-- | A compact panel for the console dock and worksheet surfaces.
panel :: Html () -> Html ()
panel = div_ [class_ "gw-panel"]

-- | A panel heading with a quiet right-aligned count or status.
panelHead :: Text -> Text -> Html ()
panelHead title meta =
    div_ [class_ "gw-panel-head"] $ do
        h2_ [class_ "gw-section-title"] (toHtml title)
        span_ [class_ "gw-section-meta"] (toHtml meta)

{- | The top of a page: a small eyebrow naming the surface, a clear one-line
title, a short orientation sentence and the page's primary actions.
-}
pageHead :: Text -> Text -> Text -> Html () -> Html ()
pageHead eyebrow title lead actions =
    header_ [class_ "gw-page-head"] $ do
        div_ [class_ "gw-page-head-copy"] $ do
            p_ [class_ "gw-eyebrow"] (toHtml eyebrow)
            h1_ [class_ "gw-page-title"] (toHtml title)
            p_ [class_ "gw-lead"] (toHtml lead)
        div_ [class_ "gw-page-actions"] actions

-- | A section heading.
sectionTitle :: Text -> Html ()
sectionTitle = h2_ [class_ "gw-section-title"] . toHtml

-- | A quiet sentence under a section heading.
sectionSubtitle :: Text -> Html ()
sectionSubtitle = p_ [class_ "gw-section-subtitle"] . toHtml

-- | A small rounded label, neutral by default.
badge :: Text -> Html ()
badge = span_ [class_ "gw-badge"] . toHtml

-- | A badge in the accent colour: counts and current things.
badgeAccent :: Text -> Html ()
badgeAccent = span_ [class_ "gw-badge gw-badge-accent"] . toHtml

-- | A badge for a completed or positive state.
badgeGood :: Text -> Html ()
badgeGood = span_ [class_ "gw-badge gw-badge-good"] . toHtml

-- | A quiet badge for meta information.
badgeMuted :: Text -> Html ()
badgeMuted = span_ [class_ "gw-badge gw-badge-muted"] . toHtml

{- | Class names for the button pattern, kept in one place so every
control has the same size, radius, hover and focus treatment.
-}
btnPrimaryClass, btnSecondaryClass, btnGhostClass, btnDangerClass, btnSmallClass :: Text
btnPrimaryClass = "gw-btn gw-btn-primary"
btnSecondaryClass = "gw-btn gw-btn-secondary"
btnGhostClass = "gw-btn gw-btn-ghost"
btnDangerClass = "gw-btn gw-btn-danger"
btnSmallClass = "gw-btn-sm"

{- | Buttons. Attributes (type, htmx, data hooks, disabled) are passed in
so the button class is reused without deciding behaviour here.
-}
btnPrimary, btnSecondary, btnGhost, btnDanger :: [Attributes] -> Html () -> Html ()
btnPrimary = btnWith btnPrimaryClass
btnSecondary = btnWith btnSecondaryClass
btnGhost = btnWith btnGhostClass
btnDanger = btnWith btnDangerClass

btnWith :: Text -> [Attributes] -> Html () -> Html ()
btnWith classes extra = button_ ([class_ classes] <> extra)

{- | A tile that makes another surface visible and states what it is for.
Used in the room's map and reference rows so a page never has to be guessed
from its name alone.
-}
toolCard :: Text -> Text -> Text -> Text -> Html ()
toolCard kind title description href =
    a_ (viewLinkAttrs href <> [class_ "gw-tool-card"]) $ do
        span_ [class_ "gw-tool-kind"] (toHtml kind)
        span_ [class_ "gw-tool-title"] (toHtml title)
        span_ [class_ "gw-tool-desc"] (toHtml description)
        span_ [class_ "gw-tool-more"] "Open →"
