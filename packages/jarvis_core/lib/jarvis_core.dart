/// Barrel export for everything an app shell (Android, Windows, ...) needs
/// from the shared Jarvis code.
library;

export 'models/agent_workflow.dart';
export 'models/api_entry.dart';
export 'models/approval_request.dart';
export 'models/briefing.dart';
export 'models/calendar_event.dart';
export 'models/chat_message.dart';
export 'models/hud_mode.dart';
export 'models/job_match.dart';
export 'models/radar_event.dart';

export 'services/api_registry_service.dart';
export 'services/api_service.dart';
export 'services/approval_service.dart';
export 'services/briefing_intent_service.dart';
export 'services/briefing_service.dart';
export 'services/github_agent_service.dart';
export 'services/greeting_service.dart';
export 'services/music_service.dart';
export 'services/notification_service.dart';
export 'services/push_notification_handler.dart';
export 'services/search_intent_service.dart';
export 'services/self_update_service.dart';
export 'services/storage_service.dart';
export 'services/voice_service.dart';

export 'state/jarvis_controller.dart';

export 'theme/hud_theme.dart';

export 'screens/agent_dashboard_screen.dart';
export 'screens/api_manager_screen.dart';
export 'screens/briefing_screen.dart';
export 'screens/home_screen.dart';
export 'screens/job_matches_screen.dart';

export 'widgets/approval_card.dart';
export 'widgets/boot_sequence_view.dart';
export 'widgets/calendar_timeline_node.dart';
export 'widgets/chat_bubble.dart';
export 'widgets/hud_app_bar.dart';
export 'widgets/hud_circle.dart';
export 'widgets/hud_more_menu_sheet.dart';
export 'widgets/hud_node_map.dart';
export 'widgets/hud_status_bar.dart';
export 'widgets/mic_button.dart';
export 'widgets/text_focus_view.dart';
export 'widgets/voice_mode_view.dart';
export 'widgets/voice_picker_sheet.dart';
