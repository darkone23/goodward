{-# LANGUAGE TemplateHaskell #-}

{- | Every asset the page loads, in one place.

Third-party files are vendored under @assets/vendor/@ at pinned versions and
embedded in the binary, so the console, htmx, Alpine and ECharts work with the
public internet unreachable. Each one still carries its sha384 integrity hash,
so the browser refuses anything but the exact bytes named here. To move a pin:
@curl -sL <url> | openssl dgst -sha384 -binary | openssl base64 -A@.
-}
module Web.Assets (
    Asset (..),
    litewind,
    htmx,
    alpine,
    echarts,
    mathjax,
    themeCss,
    appCss,
    appJs,
) where

import Data.ByteString (ByteString)
import Data.FileEmbed (embedFile)
import Data.Text (Text)

data Asset = Asset
    { assetPath :: Text
    , assetVersion :: Text
    , assetIntegrity :: Text
    , assetBytes :: ByteString
    }

litewind, htmx, alpine, echarts, mathjax :: Asset
litewind =
    Asset
        { assetPath = "/assets/vendor/litewind-2.0.1.css"
        , assetVersion = "2.0.1"
        , assetIntegrity = "sha384-vp/idfxhSZ9KDmnggIse3TSdm5J+HyE56Bwe2AG0+v1E4c/gdtZYXBHKxSJwMLha"
        , assetBytes = $(embedFile "assets/vendor/litewind-2.0.1.css")
        }
htmx =
    Asset
        { assetPath = "/assets/vendor/htmx-2.0.4.min.js"
        , assetVersion = "2.0.4"
        , assetIntegrity = "sha384-HGfztofotfshcF7+8n44JQL2oJmowVChPTg48S+jvZoztPfvwD79OC/LTtG6dMp+"
        , assetBytes = $(embedFile "assets/vendor/htmx-2.0.4.min.js")
        }
alpine =
    Asset
        { assetPath = "/assets/vendor/alpine-3.14.9.min.js"
        , assetVersion = "3.14.9"
        , assetIntegrity = "sha384-9Ax3MmS9AClxJyd5/zafcXXjxmwFhZCdsT6HJoJjarvCaAkJlk5QDzjLJm+Wdx5F"
        , assetBytes = $(embedFile "assets/vendor/alpine-3.14.9.min.js")
        }
echarts =
    Asset
        { assetPath = "/assets/vendor/echarts-6.1.0.min.js"
        , assetVersion = "6.1.0"
        , assetIntegrity = "sha384-C2iskrW/uPW46KzOjrvJIQo4YkV8lkD+QS0CrDN18IIPIpT/g2USu8bTP3nvmIAD"
        , assetBytes = $(embedFile "assets/vendor/echarts-6.1.0.min.js")
        }
mathjax =
    Asset
        { assetPath = "/assets/vendor/mathjax-4.1.3-tex-svg.js"
        , assetVersion = "4.1.3"
        , assetIntegrity = "sha384-my9P1jDckpHD+5LZsLQ0gaiCl/RMO32HaqwBtbo/25QIMVr6xXIUCg1jvdSRcvb4"
        , assetBytes = $(embedFile "assets/vendor/mathjax-4.1.3-tex-svg.js")
        }

-- | Local files, built into the program.
themeCss, appCss, appJs :: ByteString
themeCss = $(embedFile "assets/theme.css")
appCss = $(embedFile "assets/app.css")
appJs = $(embedFile "assets/app.js")
