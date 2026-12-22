# Changelog

Notable changes to PhotoVault, newest first. Versions follow
MAJOR.MINOR.PATCH: a patch fixes something, a minor version adds something, a
major version changes how vaults are stored.

## [Unreleased]

## [1.9.1] — 2026-12-03

What PhotoVault does:

- **Browse** every photo and video in the vault, or folder by folder — a
  folder shows everything in it and its subfolders — sorted by date taken,
  date created, file name, video length or at random, either way round. Every
  view opens where you left it, and PhotoVault opens on the view you were last
  in. The grid can scroll by itself at a speed you choose.
- **A map** of where each view's photos and videos were taken, from the
  locations phones record: nearby photos gather into circles with a count,
  and close in they show as thumbnails; terrain shading shows whether they
  were taken in the mountains. It's drawn on your Mac from a world map that
  comes with PhotoVault (Natural Earth, public domain), so nothing is
  downloaded and no location leaves the Mac.
- **Organize the files themselves**: drag photos onto a folder in the sidebar
  to move them there (instantly, keeping their favorites, albums and tags), or
  onto an album to add them. Undo Move puts them back.
- **Albums, favorites and smart albums.** Smart albums pick their photos from
  tag rules: include or exclude tags, match any or all. Drag albums into the
  order you want, duplicate them, and sort each one its own way.
- **Automatic tags from SigLIP 2**, if you choose it when installing: a
  model that names what's in a picture and runs on your Mac, from the
  thumbnails PhotoVault already keeps. Tags are kept in the vault's catalog:
  your photos are never rewritten. Tags are grouped under everyday names in an
  editable text file in the vault (`.Tag Groups.txt`).
- **A viewer** with zoom for photos and videos, the photo's details (file,
  dates, dimensions, the keywords already in it, its tags) and video playback
  — with Repeat and Play Next, slideshows, and one playback speed for
  every video.
- **Keyboard shortcuts** for nearly everything, shown beside each command and
  listed in Help › Keyboard Shortcuts.
- **A user manual** in the app: Help › PhotoVault User Manual (⌘?).
- **Rotate JPEGs** without re-encoding: only the orientation value changes, so
  every other byte, and the photo's dates, stay as they were.
- **Trash** with Put Back. Files leave the disk only when you empty it. When
  macOS won't let a file be deleted or moved, PhotoVault says why and offers
  ways through; **Vault › Fix Permissions…** clears what stops them, such as
  the rules Time Machine leaves on files restored from a backup.
- **Eject** from inside the app (⌘E), which is the order macOS needs: the app
  runs from the vault, so the vault can't eject while it's open.
