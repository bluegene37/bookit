// Gene - Dec, 25, 2026: extracted auth gate, unauthorized role gate, and zero-state onboarding views from AdminShellScreen
import 'package:flutter/material.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../core/widgets/bookit_logo.dart';
import '../../../../core/widgets/neumorphic_button.dart';
import '../../../../core/widgets/neumorphic_container.dart';
import '../../../../services/auth_service.dart';

class AdminZeroStateView extends StatelessWidget {
  final VoidCallback onRegisterBusinessTap;

  const AdminZeroStateView({super.key, required this.onRegisterBusinessTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark
        ? NeumorphicColors.tealLight
        : NeumorphicColors.tealPrimary;

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: NeumorphicContainer(
              padding: const EdgeInsets.all(28),
              borderRadius: 24,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const BookItLogo(size: 72),
                  const SizedBox(height: 20),
                  Text(
                    'Welcome to BookIt Workspace',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: isDark
                          ? NeumorphicColors.darkTextPrimary
                          : NeumorphicColors.lightTextPrimary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'You do not have any registered businesses yet. Choose from our curated industry templates to launch your practice, clinic, or studio in minutes.',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: isDark
                          ? NeumorphicColors.darkTextSecondary
                          : NeumorphicColors.lightTextSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  NeumorphicButton(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                    onPressed: onRegisterBusinessTap,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.add_business_rounded,
                          color: accent,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Register Your Business',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AdminAuthGate extends StatelessWidget {
  final VoidCallback onSignInTap;
  final VoidCallback onDemoAdminTap;
  final VoidCallback onReturnClientTap;

  const AdminAuthGate({
    super.key,
    required this.onSignInTap,
    required this.onDemoAdminTap,
    required this.onReturnClientTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark
        ? NeumorphicColors.tealLight
        : NeumorphicColors.tealPrimary;

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: NeumorphicContainer(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NeumorphicContainer(
                    isCircle: true,
                    width: 72,
                    height: 72,
                    child: Icon(
                      Icons.admin_panel_settings_rounded,
                      size: 38,
                      color: accent,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'BookIt Web Admin Portal',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: isDark
                          ? NeumorphicColors.darkTextPrimary
                          : NeumorphicColors.lightTextPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Please sign in with clinic administrator credentials to access practice management.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark
                          ? NeumorphicColors.darkTextSecondary
                          : NeumorphicColors.lightTextSecondary,
                    ),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: NeumorphicColors.tealPrimary,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.lock_open_rounded),
                    label: const Text(
                      'Sign In to Practice Portal',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    onPressed: onSignInTap,
                  ),
                  const SizedBox(height: 12),
                  if (AuthNotifier.isDemoModeEnabled) ...[
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.flash_on_rounded),
                      label: const Text('Quick Sign In as Demo Admin'),
                      onPressed: onDemoAdminTap,
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    icon: const Icon(Icons.arrow_back, size: 16),
                    label: const Text('Return to Client Booking Portal'),
                    onPressed: onReturnClientTap,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AdminUnauthorizedRoleGate extends StatelessWidget {
  final VoidCallback onReturnClientTap;
  final VoidCallback onSignInBusinessTap;

  const AdminUnauthorizedRoleGate({
    super.key,
    required this.onReturnClientTap,
    required this.onSignInBusinessTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: NeumorphicContainer(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NeumorphicContainer(
                    isCircle: true,
                    width: 72,
                    height: 72,
                    child: Icon(
                      Icons.shield_outlined,
                      size: 38,
                      color: NeumorphicColors.warningFor(isDark),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Access Restricted',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: isDark
                          ? NeumorphicColors.darkTextPrimary
                          : NeumorphicColors.lightTextPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Your account is currently registered as a Client. Business Owner or Administrator privileges are required to access practice operations.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark
                          ? NeumorphicColors.darkTextSecondary
                          : NeumorphicColors.lightTextSecondary,
                    ),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: NeumorphicColors.tealPrimary,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.arrow_back),
                    label: const Text(
                      'Return to Client Portal',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    onPressed: onReturnClientTap,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.switch_account_rounded),
                    label: const Text('Sign In with Business Account'),
                    onPressed: onSignInBusinessTap,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
