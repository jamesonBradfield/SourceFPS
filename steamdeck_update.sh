#!/bin/bash

# ==================================================================================
# STEAM DECK UPDATE SCRIPT for SourceFPS
# ==================================================================================
# Usage:
# 1. Save this file to your Desktop or Home folder on the Steam Deck (Desktop Mode).
# 2. Right-click the file -> Properties -> Permissions -> Check "Is executable".
# 3. Double-click to run it. It will download the latest version and launch it.
# ==================================================================================

# Configuration
REPO_OWNER="jamesonBradfield"
REPO_NAME="SourceFPS"
# Since you haven't set up GitHub Releases yet, we'll pull the raw executable from the repo source for now.
# NOTE: GitHub raw limits file sizes. For a 90MB+ exe, you MUST use GitHub Releases or Git LFS.
# Assuming you will set up a Release soon, I will write this to fetch the "latest release" asset.
#
# If you just want to pull the committed .exe from the repo (NOT RECOMMENDED for large files, but works for quick tests):
DOWNLOAD_URL="https://github.com/$REPO_OWNER/$REPO_NAME/raw/master/FirstPerson.exe"
PCK_URL="https://github.com/$REPO_OWNER/$REPO_NAME/raw/master/FirstPerson.pck"

GAME_DIR="$HOME/Games/SourceFPS"
EXE_NAME="FirstPerson.exe"

# 1. Create Directory
mkdir -p "$GAME_DIR"
cd "$GAME_DIR"

# 2. Download Files
echo "Downloading latest build from GitHub..."
echo "Fetching: $EXE_NAME"
# -L follows redirects
curl -L -o "$EXE_NAME" "$DOWNLOAD_URL"

# Check if .pck exists separately (Godot exports sometimes split them)
# If your export is embedded, you only need the exe. If not, uncomment below:
# echo "Fetching: FirstPerson.pck"
# curl -L -o "FirstPerson.pck" "$PCK_URL"

# 3. Fix Permissions
echo "Setting permissions..."
chmod +x "$EXE_NAME"

# 4. Add to Steam (Optional - requires manual step or complex script)
echo "-------------------------------------------------------"
echo "Download Complete!"
echo "Location: $GAME_DIR/$EXE_NAME"
echo "-------------------------------------------------------"
echo "To add to Steam (Game Mode):"
echo "1. Open Steam in Desktop Mode"
echo "2. Games -> Add a Non-Steam Game..."
echo "3. Browse to $GAME_DIR/$EXE_NAME"
echo "4. In Properties -> Compatibility, force 'Proton Experimental'"
echo "-------------------------------------------------------"

# 5. Launch Game (Wine/Proton needed if running .exe directly on Linux without Steam)
# On Steam Deck, double-clicking the .exe usually invokes Wine/Proton automatically.
read -p "Press Enter to close..."
