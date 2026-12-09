import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/brand.dart';
import 'auth_service.dart';

const _blue = Color(0xff4599ff);
const _sky = Color(0xff5cb2ff);
const _ice = Color(0xff8bcaff);

class SyncSplash extends StatelessWidget {
  const SyncSplash({super.key});
  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      body: Center(
        child: TweenAnimationBuilder<double>(
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 380),
          tween: Tween(begin: 0.0, end: 1.0),
          curve: Curves.easeOutCubic,
          builder: (context, value, child) => Transform.scale(
            scale: .9 + value * .1,
            child: Opacity(opacity: value, child: child),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SyncLogo(size: 68),
              const SizedBox(height: 16),
              Text(
                'SyncSpace',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              const Text('Work together. Anywhere. Anytime.'),
              const SizedBox(height: 24),
              const SizedBox(
                width: 92,
                child: LinearProgressIndicator(
                  semanticsLabel: 'Opening SyncSpace',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SyncOnboarding extends StatefulWidget {
  const SyncOnboarding({super.key, required this.onFinish});
  final VoidCallback onFinish;
  @override
  State<SyncOnboarding> createState() => _SyncOnboardingState();
}

class _SyncOnboardingState extends State<SyncOnboarding> {
  final _controller = PageController();
  var _page = 0;

  static const _steps = [
    (
      Icons.dashboard_customize_outlined,
      _blue,
      'YOUR WORKSPACE',
      'Make room for your best work.',
      'Keep your plans and tasks together in a workspace built for focus.',
    ),
    (
      Icons.checklist_rounded,
      _sky,
      'FROM IDEA TO ACTION',
      'See what matters next.',
      'Turn priorities into tasks, give them dates, and track progress as work changes.',
    ),
    (
      Icons.wifi_off_rounded,
      _ice,
      'WORK WHERE YOU ARE',
      'Keep going without a connection.',
      'Open a workspace on this device to use local tools without a cloud account. Device-only work stays on this device.',
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_page == _steps.length - 1) {
      widget.onFinish();
    } else if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpToPage(_page + 1);
    } else {
      _controller.nextPage(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const SyncLogo(size: 38),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'SyncSpace',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: widget.onFinish,
                        child: const Text('Skip'),
                      ),
                    ],
                  ),
                  Expanded(
                    child: PageView.builder(
                      controller: _controller,
                      itemCount: _steps.length,
                      onPageChanged: (page) => setState(() => _page = page),
                      itemBuilder: (context, index) {
                        final (icon, color, eyebrow, heading, description) =
                            _steps[index];
                        return Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.symmetric(vertical: 18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: double.infinity,
                                  height: 176,
                                  decoration: BoxDecoration(
                                    gradient: RadialGradient(
                                      center: const Alignment(.35, -.3),
                                      radius: 1.1,
                                      colors: [
                                        color.withValues(alpha: .27),
                                        const Color(0xff0e1624),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(28),
                                    border: Border.all(
                                      color: color.withValues(alpha: .28),
                                    ),
                                  ),
                                  child: CustomPaint(
                                    painter: _OnboardingOrbit(color),
                                    child: Center(
                                      child: Container(
                                        width: 76,
                                        height: 76,
                                        decoration: BoxDecoration(
                                          color: const Color(0xff172d50),
                                          borderRadius: BorderRadius.circular(
                                            22,
                                          ),
                                          border: Border.all(
                                            color: color.withValues(alpha: .45),
                                          ),
                                        ),
                                        child: Icon(
                                          icon,
                                          size: 35,
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.onPrimaryContainer,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 27),
                                Text(
                                  eyebrow,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: theme.colorScheme.primary,
                                    letterSpacing: 1.35,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 9),
                                Text(
                                  heading,
                                  style: theme.textTheme.displaySmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -1.65,
                                    height: 1.08,
                                  ),
                                ),
                                const SizedBox(height: 13),
                                Text(
                                  description,
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    height: 1.45,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  Row(
                    children: [
                      Semantics(
                        label: 'Step ${_page + 1} of ${_steps.length}',
                        child: Row(
                          children: [
                            for (var i = 0; i < _steps.length; i++)
                              ExcludeSemantics(
                                child: AnimatedContainer(
                                  duration:
                                      MediaQuery.disableAnimationsOf(context)
                                      ? Duration.zero
                                      : const Duration(milliseconds: 180),
                                  margin: const EdgeInsets.only(right: 5),
                                  width: i == _page ? 18 : 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(6),
                                    color: i == _page
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.outlineVariant,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      FilledButton.icon(
                        onPressed: _next,
                        icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                        label: Text(
                          _page == _steps.length - 1 ? 'Get started' : 'Next',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OnboardingOrbit extends CustomPainter {
  const _OnboardingOrbit(this.accent);
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final width = size.width > 200 ? 200.0 : size.width * .78;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-.33);
    final ring = Paint()
      ..color = accent.withValues(alpha: .20)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final scale in [.78, 1.0, 1.17]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: width * scale,
          height: 79 * scale,
        ),
        ring,
      );
    }
    canvas.drawCircle(Offset(width * .49, 1), 3, Paint()..color = accent);
    canvas.drawCircle(
      Offset(-width * .56, -9),
      2,
      Paint()..color = accent.withValues(alpha: .7),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OnboardingOrbit oldDelegate) =>
      accent != oldDelegate.accent;
}

class _AuthFrame extends StatelessWidget {
  const _AuthFrame({
    required this.eyebrow,
    required this.heading,
    required this.subtitle,
    required this.children,
  });
  final String eyebrow;
  final String heading;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 465),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 25,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xff18253a),
                      Color(0xff11161f),
                      Color(0xff11161f),
                    ],
                    stops: [0, .53, 1],
                  ),
                  border: Border.all(color: colors.outlineVariant),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Row(
                      children: [
                        SyncLogo(),
                        SizedBox(width: 10),
                        Text(
                          'SyncSpace',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -.65,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 26),
                    Text(
                      eyebrow,
                      style: theme.textTheme.labelMedium?.copyWith(
                        letterSpacing: 1.35,
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Semantics(
                      header: true,
                      child: Text(
                        heading,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: -1.05,
                          height: 1.12,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.42,
                      ),
                    ),
                    const SizedBox(height: 21),
                    ...children,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.text, {this.error = false});
  final String text;
  final bool error;
  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.only(top: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: error ? palette.errorContainer : palette.secondaryContainer,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              error ? Icons.error_outline : Icons.info_outline,
              size: 18,
              color: error
                  ? palette.onErrorContainer
                  : palette.onSecondaryContainer,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  color: error
                      ? palette.onErrorContainer
                      : palette.onSecondaryContainer,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _Mode { login, register, reset }

class SignInScreen extends StatefulWidget {
  const SignInScreen({
    super.key,
    required this.auth,
    required this.openDeviceWorkspace,
    this.startupError,
  });
  final WorkspaceAuth? auth;
  final VoidCallback openDeviceWorkspace;
  final String? startupError;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  var _mode = _Mode.login;
  var _busy = false;
  var _showPassword = false;
  String? _notice;
  String? _error;

  void _switch(_Mode mode) => setState(() {
    _mode = mode;
    _notice = null;
    _error = null;
    _showPassword = false;
    _password.clear();
  });

  @override
  void dispose() {
    for (final field in [_name, _email, _password]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _execute({bool google = false}) async {
    final auth = widget.auth;
    if (_busy ||
        auth == null ||
        (!google && !(_form.currentState?.validate() ?? false))) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _notice = null;
      _error = null;
    });
    try {
      if (google) {
        await auth.signInWithGoogle();
      } else {
        switch (_mode) {
          case _Mode.login:
            await auth.signIn(_email.text.trim(), _password.text);
          case _Mode.register:
            await auth.register(
              _name.text.trim(),
              _email.text.trim(),
              _password.text,
            );
          case _Mode.reset:
            await auth.sendReset(_email.text.trim());
            if (mounted) {
              setState(
                () => _notice =
                    'If this email has an account, a Firebase reset link will arrive shortly. Open it to choose a new password.',
              );
            }
        }
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = describeAuthError(error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final configured = widget.auth != null;
    final isRegister = _mode == _Mode.register;
    final isReset = _mode == _Mode.reset;
    final title = !configured
        ? 'Start a workspace'
        : isRegister
        ? 'Create an account'
        : isReset
        ? 'Reset your password'
        : 'Welcome back';
    final subtitle = !configured
        ? 'Cloud sign-in is not configured in this build. Open a device-only workspace to get started.'
        : isRegister
        ? 'Set up your account, then verify your email address.'
        : isReset
        ? 'We’ll send a password reset link to your email.'
        : 'Sign in to continue to your workspace.';
    return _AuthFrame(
      eyebrow: 'YOUR WORK, IN SYNC',
      heading: title,
      subtitle: subtitle,
      children: [
        if (widget.startupError != null)
          _Notice(widget.startupError!, error: true),
        if (configured)
          AutofillGroup(
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isRegister) ...[
                    TextFormField(
                      controller: _name,
                      enabled: !_busy,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.name],
                      inputFormatters: [LengthLimitingTextInputFormatter(80)],
                      decoration: const InputDecoration(
                        labelText: 'Display name',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                      validator: (value) => (value ?? '').trim().isEmpty
                          ? 'Enter your display name.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: _email,
                    enabled: !_busy,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: isReset
                        ? TextInputAction.done
                        : TextInputAction.next,
                    autofillHints: const [AutofillHints.email],
                    inputFormatters: [LengthLimitingTextInputFormatter(254)],
                    decoration: const InputDecoration(
                      labelText: 'Email address',
                      prefixIcon: Icon(Icons.mail_outline),
                    ),
                    validator: (value) =>
                        !RegExp(
                          r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                        ).hasMatch((value ?? '').trim())
                        ? 'Enter a valid email address.'
                        : null,
                    onFieldSubmitted: isReset ? (_) => _execute() : null,
                  ),
                  if (!isReset) ...[
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _password,
                      enabled: !_busy,
                      obscureText: !_showPassword,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.done,
                      autofillHints: [
                        isRegister
                            ? AutofillHints.newPassword
                            : AutofillHints.password,
                      ],
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          tooltip: _showPassword
                              ? 'Hide password'
                              : 'Show password',
                          onPressed: () =>
                              setState(() => _showPassword = !_showPassword),
                          icon: Icon(
                            _showPassword
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                        ),
                      ),
                      validator: (value) => (value ?? '').isEmpty
                          ? 'Enter your password.'
                          : isRegister && value!.length < 8
                          ? 'Use at least eight characters.'
                          : null,
                      onFieldSubmitted: (_) => _execute(),
                    ),
                  ],
                  const SizedBox(height: 15),
                  FilledButton(
                    onPressed: _busy ? null : () => _execute(),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: _busy
                          ? const SizedBox(
                              height: 19,
                              width: 19,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                semanticsLabel: 'Working',
                              ),
                            )
                          : Text(
                              isRegister
                                  ? 'Create account'
                                  : isReset
                                  ? 'Send reset link'
                                  : 'Sign in',
                            ),
                    ),
                  ),
                  if (!isReset && WorkspaceAuth.googleAvailable) ...[
                    const SizedBox(height: 9),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : () => _execute(google: true),
                      icon: const Icon(Icons.account_circle_outlined, size: 18),
                      label: const Text('Continue with Google'),
                    ),
                  ],
                  if (_notice != null) _Notice(_notice!),
                  if (_error != null) _Notice(_error!, error: true),
                  Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      if (_mode == _Mode.login) ...[
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => _switch(_Mode.register),
                          child: const Text('Create account'),
                        ),
                        TextButton(
                          onPressed: _busy ? null : () => _switch(_Mode.reset),
                          child: const Text('Forgot password?'),
                        ),
                      ] else
                        TextButton(
                          onPressed: _busy ? null : () => _switch(_Mode.login),
                          child: const Text('Back to sign in'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        if (configured) const Divider(height: 24),
        OutlinedButton.icon(
          onPressed: _busy ? null : widget.openDeviceWorkspace,
          icon: const Icon(Icons.devices_other_outlined, size: 18),
          label: const Text('Use device-only workspace'),
        ),
        const SizedBox(height: 7),
        Text(
          'No account needed. Local work does not sync or merge with your cloud account.',
          style: Theme.of(context).textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({
    super.key,
    required this.auth,
    required this.email,
    required this.verified,
  });
  final WorkspaceAuth auth;
  final String email;
  final Future<void> Function() verified;
  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  var _busy = false;
  String? _notice;
  String? _error;
  DateTime? _lastSent;

  Future<void> _run(String action) async {
    if (_busy) return;
    if (action == 'resend' &&
        _lastSent != null &&
        DateTime.now().difference(_lastSent!) < const Duration(seconds: 30)) {
      setState(
        () => _notice =
            'Wait 30 seconds after sending a link before trying again.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _notice = null;
      _error = null;
    });
    try {
      switch (action) {
        case 'verify':
          if (await widget.auth.refreshVerification()) {
            await widget.verified();
          } else if (mounted) {
            setState(
              () => _notice =
                  'Your email is not verified yet. Open the link in your inbox, then check again.',
            );
          }
        case 'resend':
          await widget.auth.resendVerification();
          if (mounted) {
            setState(() {
              _lastSent = DateTime.now();
              _notice =
                  'Verification email requested. Check your inbox and spam folder.';
            });
          }
        case 'signout':
          await widget.auth.signOut();
      }
    } catch (error) {
      if (mounted) setState(() => _error = describeAuthError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _AuthFrame(
    eyebrow: 'ONE LAST STEP',
    heading: 'Verify your email',
    subtitle:
        'Look for a verification link for ${widget.email}. Open it, then confirm below.',
    children: [
      FilledButton.icon(
        onPressed: _busy ? null : () => _run('verify'),
        icon: const Icon(Icons.mark_email_read_outlined, size: 18),
        label: Text(_busy ? 'Working…' : 'I verified my email'),
      ),
      OutlinedButton(
        onPressed: _busy ? null : () => _run('resend'),
        child: const Text('Resend verification'),
      ),
      TextButton(
        onPressed: _busy ? null : () => _run('signout'),
        child: const Text('Sign out'),
      ),
      if (_notice != null) _Notice(_notice!),
      if (_error != null) _Notice(_error!, error: true),
    ],
  );
}
