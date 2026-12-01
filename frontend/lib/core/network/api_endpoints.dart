/// The single place that defines backend paths.
///
/// Paths are kept exactly as the existing Express API expects so the frontend
/// refactor does not change any backend contract.
abstract final class ApiEndpoints {
  static const String authSignup = '/api/auth/signup';
  static const String authLogin = '/api/auth/login';
  static const String authRefresh = '/api/auth/refresh';
  static const String authLogout = '/api/auth/logout';
  static const String authMe = '/api/auth/me';
  static const String aiChat = '/api/ai/chat';
  static const String aiDraft = '/api/ai/draft';
  static const String assistantAct = '/api/assistant/act';
  static const String assistantConfirmAction = '/api/assistant/confirm-action';
  static const String assistantCancelAction = '/api/assistant/cancel-action';
  static const String tasks = '/api/tasks';
  static String task(String id) => '/api/tasks/$id';
  static const String groups = '/api/groups';
  static String group(String id) => '/api/groups/$id';
  static String groupMembers(String id) => '/api/groups/$id/members';
  static const String invitations = '/api/invitations';
  static const String invitationAccept = '/api/invitations/accept';
  static const String calendar = '/api/calendar';
  static const String calendarConflicts = '/api/calendar/conflicts';
  static String calendarById(String id) => '/api/calendar/$id';

  static const String authForgotPassword = '/api/auth/forgot-password';

  static const String authResetPassword = '/api/auth/reset-password';

  /// Administrative API (requires an `admin`-role session).
  static const String adminUsers = '/api/admin/users';
  static const String adminStats = '/api/admin/stats';
  static String adminUserStatus(String id) => '/api/admin/users/$id/status';
}
