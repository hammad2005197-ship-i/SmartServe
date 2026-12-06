import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../screens/auth/auth_screen.dart';
import '../screens/auth/role_selection_screen.dart';
import '../screens/auth/verify_email_screen.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Route<T> fadeRoute<T>(Widget page) => PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (_, a, __, child) => FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.03), end: Offset.zero).animate(a),
          child: child,
        ),
      ),
    );

Future<T?> push<T>(BuildContext context, Widget page) => Navigator.of(context).push<T>(fadeRoute(page));

/// Replaces the whole stack (used after login / logout / role switch).
void goRoot(BuildContext context, Widget page) =>
    Navigator.of(context).pushAndRemoveUntil(fadeRoute(page), (_) => false);

void goRootGlobal(Widget page) => navigatorKey.currentState?.pushAndRemoveUntil(fadeRoute(page), (_) => false);

/// After any successful authentication: verify email first, then show Role Selection.
void routeAfterAuth(BuildContext context) {
  final auth = context.read<AuthProvider>();
  if (!auth.isLoggedIn) {
    goRoot(context, const AuthScreen());
  } else if (!auth.user!.emailVerified) {
    goRoot(context, const VerifyEmailScreen());
  } else {
    goRoot(context, const RoleSelectionScreen());
  }
}
