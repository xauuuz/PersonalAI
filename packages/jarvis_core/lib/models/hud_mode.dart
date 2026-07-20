/// Drives HudCircle's animation character - separate from the blue/yellow/
/// red/green status *color* (see JarvisController.statusHudColor), since
/// e.g. listening is always a bright cyan-white regardless of status.
enum HudMode { idle, working, listening, speaking, error }
