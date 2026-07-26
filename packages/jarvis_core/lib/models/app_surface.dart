/// The surfaces the app can show. There is no nav bar and no swiping
/// between them - which one is visible is driven entirely by what the
/// user says or types (see ScreenIntentService), rendered via
/// AppSurfaceShell's dissolve transition. Always starts on [command].
enum AppSurface { command, plan, build, network, agentChat }
