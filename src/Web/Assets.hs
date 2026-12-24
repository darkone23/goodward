{-# LANGUAGE TemplateHaskell #-}

{- | Every asset the page loads, in one place.

Third-party files come from a CDN at a pinned version with an integrity
hash, so the browser refuses anything but the exact bytes named here. To
move a pin: @curl -sL <url> | openssl dgst -sha384 -binary | openssl base64 -A@.
-}
module Web.Assets (
    CdnAsset (..),
    litewind,
    htmx,
    alpine,
    echarts,
    themeCss,
    appCss,
    appJs,
) where

import Data.ByteString (ByteString)
import Data.FileEmbed (embedFile)
import Data.Text (Text)

data CdnAsset = CdnAsset {assetUrl :: Text, assetIntegrity :: Text}

litewind, htmx, alpine, echarts :: CdnAsset
litewind = CdnAsset "https://cdn.html-first.com/litewind-2.0.1.css" "sha384-vp/idfxhSZ9KDmnggIse3TSdm5J+HyE56Bwe2AG0+v1E4c/gdtZYXBHKxSJwMLha"
htmx = CdnAsset "https://cdn.jsdelivr.net/npm/htmx.org@2.0.4/dist/htmx.min.js" "sha384-HGfztofotfshcF7+8n44JQL2oJmowVChPTg48S+jvZoztPfvwD79OC/LTtG6dMp+"
alpine = CdnAsset "https://cdn.jsdelivr.net/npm/alpinejs@3.14.9/dist/cdn.min.js" "sha384-9Ax3MmS9AClxJyd5/zafcXXjxmwFhZCdsT6HJoJjarvCaAkJlk5QDzjLJm+Wdx5F"
echarts = CdnAsset "https://cdn.jsdelivr.net/npm/echarts@6.1.0/dist/echarts.min.js" "sha384-C2iskrW/uPW46KzOjrvJIQo4YkV8lkD+QS0CrDN18IIPIpT/g2USu8bTP3nvmIAD"

-- | Local files, built into the program.
themeCss, appCss, appJs :: ByteString
themeCss = $(embedFile "assets/theme.css")
appCss = $(embedFile "assets/app.css")
appJs = $(embedFile "assets/app.js")
