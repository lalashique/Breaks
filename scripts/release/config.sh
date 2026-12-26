# Release settings. Nothing here is secret: the private keys stay in the Keychain.
BUNDLE_ID="${BUNDLE_ID:-local.breaksfork}"          # changing this loses everyone's data
SIGN_IDENTITY="${SIGN_IDENTITY:-Breaks Fork Signing}"
KEY_ACCOUNT="${KEY_ACCOUNT:-breaksfork}"
PUBLIC_ED_KEY="Sf1NyJL0U2h5Xgl0XUmwGndSae684COBLH+hqQk20CE="
REPO="${REPO:-lalashique/Breaks}"                   # owner/name on GitHub
FEED_URL="${FEED_URL:-${REPO:+https://github.com/$REPO/releases/latest/download/appcast.xml}}"
SPARKLE_VERSION=2.11.1
SPARKLE_SHA256=d1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98
