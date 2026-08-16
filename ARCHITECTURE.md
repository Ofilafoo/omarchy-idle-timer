# Architecture

## Overview

Idle Timer is an Omarchy bar-widget plugin. `manifest.json` declares the stable plugin identity and loads `BarWidget.qml`. The QML component presents current status and launches small user-level scripts for persistent state changes.

## Components

- `BarWidget.qml` owns presentation, pointer and keyboard interaction, polling, and visible process diagnostics.
- `cycle-timer` atomically updates only `.idle.screensaver` and `.idle.lock` in Omarchy's `shell.json`.
- `stay-awake-for` starts, replaces, expires, or resumes a Stay Awake period and preserves the prior screensaver toggle.
- `cleanup` stops only the plugin's transient user units and restores only state for which the plugin has an ownership record.

## Persistence and serialization

Runtime state lives below `~/.local/state/omarchy/io.github.ofilafoo.idle-timer`. Locks live in its `locks/` subdirectory:

- `shell-config.lock` serializes the plugin's configuration mutations.
- `operation.lock` serializes Stay Awake and cleanup actions.

Stay Awake and cleanup acquire the legacy top-level `operation.lock` before the new `locks/operation.lock`. The legacy inode remains in place for update compatibility with a process started by an older plugin version. Every new caller uses the same acquisition order, avoiding deadlocks.

Lock paths are never removed or replaced at runtime. This is essential: unlinking an actively locked file permits a later process to create a new inode, splitting callers across two independent `flock` domains.

Configuration changes take the lock before validating and reading the current file, produce a same-directory temporary file, preserve permissions, and atomically rename it. Unrelated JSON fields survive.

## Stay Awake lifecycle

A temporary period records the previous screensaver state, creates the shared Omarchy indicator, enables `screensaver-off`, stores a deadline, and schedules a uniquely named transient systemd user timer. Its service calls `stay-awake-for resume`. Resume and cleanup use the same operation lock, so restoration and ownership cleanup happen once at a time.

The saved previous-state file is also the ownership record for the shared indicator. Without that record, cleanup does not change the user's current screensaver toggle or remove the shared indicator.

## Trust boundaries

The plugin runs without a sandbox as the logged-in user. Scripts validate inputs, reject a symlinked configuration file, quote paths, use no root privileges, and make no runtime network requests. Tests replace systemd and Omarchy commands with controlled doubles and use a temporary `HOME`.
