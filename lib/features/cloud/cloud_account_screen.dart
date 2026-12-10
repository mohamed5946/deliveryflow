// v27.33 — Cloud account screen.
//
// FIRST-RUN / ACCOUNT CHOICE (Mohamed's flow): a signed-out user
// NEVER lands straight on a login form. This screen FIRST offers
// two choices — "إنشاء حساب" (Create account) or "لدي حساب بالفعل"
// (Already have an account). The invite-code gate runs BEFORE this
// screen for fresh installs (router forces /register while
// settings.registered is false); upgraders (gate already passed)
// reach this choice directly, with a first-login migration offer
// for their local data after they sign in.
//
// LOGIN: ONE identifier field + password. The identifier may be a
// username, a phone number, or an email — the backend resolves it
// to the Firebase email account (see login_identifier.dart).
// Sign-up collects username + phone + email + password; username
// and phone are each unique (live availability check while typing
// + mapping-doc check at sign-up + create-only rules server-side).
// A taken username shows EXACTLY: "الـ username ده اتاخد قبل كده،
// اختار username تاني" (and the equivalent phone message).
//
// FORCED PASSWORD CHANGE: when the signed-in account's user doc has
// mustChangePassword=true (set ONLY by the project owner in the
// Firebase console for the admin account — there is NO default or
// initial password anywhere in code), this screen shows ONLY the
// password-change form: no dashboard access, no data, no skip.
// After a successful change the flag clears and normal access
// resumes. The old password stops working immediately (Firebase).
//
// SESSION: closing, backgrounding, or rebooting NEVER logs out —
// Firebase Auth persistence restores the session at startup (see
// main()). The ONLY logout path is the explicit Sign out button
// below, with a confirmation dialog; it clears the per-account
// cloud cache and returns here, to the account-choice screen.
//
// Passwords are never stored anywhere by this app — they go only
// to Firebase Auth. A phone number alone NEVER authorizes a
// password change: in-app change requires the current password,
// and the forgot flow is email-reset-link only (v1).
//
// v27.35 — Sign up with Google: the sign-up form gains a Google
// button. Google sign-in alone creates NO profile in this flow: a
// first-time Google user completes username + phone (each unique,
// live-checked) before the driver profile + login mappings are
// written. A Google identity that already has an account signs
// straight in. No auto-linking: a Google account stays separate
// from an Email/Password account with the same email.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/cloud/cloud_providers.dart';
import '../../core/cloud/cloud_services.dart';
import '../../core/cloud/cloud_types.dart';
import '../../core/cloud/login_identifier.dart';
import '../../core/providers.dart';
import '../../theme/design_system.dart';
import 'cloud_download_apply.dart';
import 'local_migration.dart';

enum _AccountView { choice, signIn, signUp, googleSignUp }

class CloudAccountScreen extends ConsumerStatefulWidget {
  const CloudAccountScreen({super.key});

  @override
  ConsumerState<CloudAccountScreen> createState() =>
      _CloudAccountScreenState();
}

class _CloudAccountScreenState extends ConsumerState<CloudAccountScreen> {
  final _identifierCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  _AccountView _view = _AccountView.choice;
  bool? _usernameAvailable;
  Timer? _usernameTimer;
  bool? _phoneAvailable;
  Timer? _phoneTimer;
  bool _migrationOffered = false;
  bool _syncing = false;
  String? _formError;

  // v27.35 payout preferences (driver's own; managers only read
  // them). The controllers track the signed-in account: when the
  // account changes, the form reloads from that account's prefs.
  final _payoutNumberCtrl = TextEditingController();
  final _payoutNameCtrl = TextEditingController();
  CloudPayoutMethod _payoutMethod = CloudPayoutMethod.none;
  String? _payoutUid;
  String? _payoutError;
  bool _payoutSaving = false;

  @override
  void dispose() {
    for (final c in [
      _identifierCtrl,
      _passwordCtrl,
      _usernameCtrl,
      _phoneCtrl,
      _emailCtrl,
      _payoutNumberCtrl,
      _payoutNameCtrl,
    ]) {
      c.dispose();
    }
    _usernameTimer?.cancel();
    _phoneTimer?.cancel();
    super.dispose();
  }

  void _onUsernameChanged(String value) {
    _usernameTimer?.cancel();
    if (value.trim().isEmpty) {
      setState(() => _usernameAvailable = null);
      return;
    }
    _usernameTimer = Timer(const Duration(milliseconds: 600), () async {
      try {
        final available = await ref
            .read(cloudAccountProvider.notifier)
            .isUsernameAvailable(value);
        if (mounted) setState(() => _usernameAvailable = available);
      } catch (_) {
        // Unconfigured backend: hide the availability note.
        if (mounted) setState(() => _usernameAvailable = null);
      }
    });
  }

  void _onPhoneChanged(String value) {
    _phoneTimer?.cancel();
    if (value.trim().isEmpty) {
      setState(() => _phoneAvailable = null);
      return;
    }
    _phoneTimer = Timer(const Duration(milliseconds: 600), () async {
      try {
        final available = await ref
            .read(cloudAccountProvider.notifier)
            .isPhoneAvailable(value);
        if (mounted) setState(() => _phoneAvailable = available);
      } catch (_) {
        // Unconfigured backend: hide the availability note.
        if (mounted) setState(() => _phoneAvailable = null);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final configured = ref.watch(cloudConfiguredProvider);
    final state = ref.watch(cloudAccountProvider);
    final account = state.account;
    // Display errors without the "Exception: " prefix so mapped
    // messages (e.g. the taken-username message) show EXACTLY.
    final errorText = (state.error ?? _formError)
        ?.replaceFirst('Exception: ', '');
    // v27.35 payout form: reload from the signed-in account whenever
    // the account changes (sign-in, sign-out, another account).
    // Assigning controller text during build is safe here because it
    // happens at most once per account change, before the fields
    // render, and never triggers a rebuild by itself.
    if (account != null &&
        !account.mustChangePassword &&
        _payoutUid != account.uid) {
      _payoutUid = account.uid;
      _payoutMethod = account.payoutMethod;
      _payoutNumberCtrl.text = account.payoutNumber;
      _payoutNameCtrl.text = account.payoutName;
      _payoutError = null;
    }
    return GlassScaffold(
      appBar: AppBar(title: const Text('Cloud account')),
      body: SingleChildScrollView(
        padding: GlassTokens.screenPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!configured)
              const GlassCard(
                child: Text(
                  'Cloud not configured yet: connect a Firebase '
                  'project (google-services.json, Auth enabled, '
                  'Firestore created, rules pasted) to enable '
                  'sign-in and sync. Until then the app keeps '
                  'working local-only.',
                ),
              ),
            if (account != null) ...[
              if (account.mustChangePassword) ...[
                // FORCED CHANGE: nothing else is reachable from here
                // — no Management button, no data, no skip. Sign-out
                // is still allowed (it ends the session; signing
                // back in forces the change again until completed).
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'يجب تغيير كلمة المرور قبل استخدام التطبيق',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'This account requires a password change '
                        'before any access. Enter the current '
                        'password and a new one.',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _ChangePasswordForm(
                  key: const ValueKey('forcedChangePasswordForm'),
                  onDone: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Password changed'),
                      ),
                    );
                  },
                ),
              ] else ...[
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        account.username.isEmpty
                            ? account.email
                            : account.username,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(account.email),
                      if (account.phone.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(account.phone),
                      ],
                      const SizedBox(height: 4),
                      Text(
                        'Role: ${account.role.name}'
                        '${account.isManager ? ' — you can open Management' : ''}',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // v27.35 manual sync: downloads the driver's cloud
                // days (manager edits included) and applies them to
                // local data, so a manager's change shows up in his
                // day/week views. Never a dead button: while syncing
                // it disables + shows progress, and it always reports
                // the result (days updated, up to date, or the error).
                if (_syncing) ...[
                  const LinearProgressIndicator(),
                  const SizedBox(height: 12),
                ],
                GlassButton(
                  key: const ValueKey('cloudSyncButton'),
                  label: 'Sync cloud data',
                  icon: Icons.sync_rounded,
                  onPressed: _syncing ? null : () => _runSync(),
                ),
                const SizedBox(height: 12),
                if (account.isManager)
                  GlassButton(
                    label: 'Open Management',
                    icon: Icons.supervisor_account_rounded,
                    onPressed: () => context.push('/management'),
                  ),
                const SizedBox(height: 12),
                GlassButton(
                  label: 'Change username',
                  icon: Icons.person_rounded,
                  primary: false,
                  onPressed: () => _changeUsernameDialog(context),
                ),
                const SizedBox(height: 12),
                GlassButton(
                  label: 'Change password',
                  icon: Icons.lock_rounded,
                  primary: false,
                  onPressed: () => _changePasswordDialog(context),
                ),
                const SizedBox(height: 12),
                // v27.35 payout preferences (driver's own): how the
                // manager should pay this driver's weekly salary.
                // Number + wallet name are required for InstaPay and
                // Vodafone Cash, not needed for Manual. Managers
                // only READ these (Payouts list) — they cannot edit
                // them from the app.
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Payout method',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'How should the manager pay your weekly salary?',
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final m in [
                            CloudPayoutMethod.instapay,
                            CloudPayoutMethod.vodafoneCash,
                            CloudPayoutMethod.manual,
                          ])
                            ChoiceChip(
                              key: ValueKey('cloudPayoutMethod-${m.name}'),
                              label: Text(m.label),
                              selected: _payoutMethod == m,
                              onSelected: (_) => setState(() {
                                _payoutMethod = m;
                                _payoutError = null;
                              }),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const ValueKey('cloudPayoutNumberField'),
                        controller: _payoutNumberCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Payment number',
                          hintText:
                              'Number money is transferred to (required '
                              'for InstaPay and Vodafone Cash)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const ValueKey('cloudPayoutNameField'),
                        controller: _payoutNameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Wallet display name',
                          hintText:
                              'Name as shown in the wallet app (required '
                              'for InstaPay and Vodafone Cash)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      if (_payoutError != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _payoutError!,
                          key: const ValueKey('cloudPayoutErrorText'),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      GlassButton(
                        key: const ValueKey('cloudPayoutSaveButton'),
                        label: 'Save payout preferences',
                        icon: Icons.wallet_rounded,
                        onPressed:
                            _payoutSaving ? null : () => _savePayout(),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              GlassButton(
                label: 'Sign out',
                icon: Icons.logout_rounded,
                primary: false,
                onPressed: () => _confirmSignOut(context),
              ),
            ] else if (_view == _AccountView.choice) ...[
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Sign in to sync your data across devices, or '
                      'create a cloud account. You can keep using '
                      'the app local-only without an account.',
                    ),
                    // v27.35 blacklist: a restored session that turned
                    // out to be blocked seeds this error — show it
                    // on the choice view too, not only the forms.
                    if (errorText != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        errorText,
                        key: const ValueKey('cloudErrorText'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    GlassButton(
                      key: const ValueKey('cloudChoiceCreate'),
                      label: 'إنشاء حساب',
                      icon: Icons.person_add_rounded,
                      onPressed: () =>
                          setState(() => _view = _AccountView.signUp),
                    ),
                    const SizedBox(height: 12),
                    GlassButton(
                      key: const ValueKey('cloudChoiceExisting'),
                      label: 'لدي حساب بالفعل',
                      icon: Icons.login_rounded,
                      primary: false,
                      onPressed: () =>
                          setState(() => _view = _AccountView.signIn),
                    ),
                  ],
                ),
              ),
            ] else if (_view == _AccountView.signIn) ...[
              GlassCard(
                child: Column(
                  children: [
                    TextField(
                      key: const ValueKey('cloudIdentifierField'),
                      controller: _identifierCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Username, phone, or email',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const ValueKey('cloudPasswordField'),
                      controller: _passwordCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Password',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (state.busy)
                      const CircularProgressIndicator()
                    else ...[
                      GlassButton(
                        key: const ValueKey('cloudSignInButton'),
                        label: 'Sign in',
                        icon: Icons.login_rounded,
                        onPressed: _submitSignIn,
                      ),
                      const SizedBox(height: 12),
                      GlassButton(
                        key: const ValueKey('cloudGoogleSignInButton'),
                        label: 'Sign in with Google',
                        icon: Icons.account_circle_rounded,
                        primary: false,
                        onPressed: _submitGoogle,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Use one sign-in method per account: a Google '
                        'login is a separate account from an Email / '
                        'Password login with the same email.',
                      ),
                      TextButton(
                        key: const ValueKey('cloudForgotLink'),
                        onPressed: () => _forgotDialog(context),
                        child: const Text('Forget password or username'),
                      ),
                    ],
                    if (errorText != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        errorText,
                        key: const ValueKey('cloudErrorText'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              TextButton(
                onPressed: () =>
                    setState(() => _view = _AccountView.choice),
                child: const Text('Back to account choices'),
              ),
            ] else if (_view == _AccountView.googleSignUp) ...[
              GlassCard(
                child: Column(
                  children: [
                    Text(
                      'Creating account for '
                      '${state.pendingGoogle?.email ?? ''}',
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const ValueKey('cloudGoogleUsernameField'),
                      controller: _usernameCtrl,
                      onChanged: _onUsernameChanged,
                      decoration: const InputDecoration(
                        labelText: 'Username',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    if (_usernameAvailable != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        _usernameAvailable!
                            ? 'الـ username ده متاح'
                            : 'الـ username ده اتاخد قبل كده، اختار username تاني',
                        key: const ValueKey('cloudUsernameAvailability'),
                        style: TextStyle(
                          color: _usernameAvailable!
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      key: const ValueKey('cloudGooglePhoneField'),
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      onChanged: _onPhoneChanged,
                      decoration: const InputDecoration(
                        labelText: 'Phone (Egypt, e.g. 01xxxxxxxxx)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    if (_phoneAvailable != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        _phoneAvailable!
                            ? 'رقم الموبايل ده متاح'
                            : phoneTakenMessage,
                        key: const ValueKey('cloudGooglePhoneAvailability'),
                        style: TextStyle(
                          color: _phoneAvailable!
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (state.busy)
                      const CircularProgressIndicator()
                    else
                      GlassButton(
                        key: const ValueKey('cloudGoogleCompleteButton'),
                        label: 'Create account',
                        icon: Icons.person_add_rounded,
                        onPressed: _submitGoogleComplete,
                      ),
                    if (errorText != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        errorText,
                        key: const ValueKey('cloudErrorText'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              TextButton(
                onPressed: () async {
                  await ref
                      .read(cloudAccountProvider.notifier)
                      .cancelGoogleSignUp();
                  if (mounted) {
                    setState(() => _view = _AccountView.choice);
                  }
                },
                child: const Text('Back to account choices'),
              ),
            ] else ...[
              GlassCard(
                child: Column(
                  children: [
                    TextField(
                      key: const ValueKey('cloudUsernameField'),
                      controller: _usernameCtrl,
                      onChanged: _onUsernameChanged,
                      decoration: const InputDecoration(
                        labelText: 'Username',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    if (_usernameAvailable != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        _usernameAvailable!
                            ? 'الـ username ده متاح'
                            : 'الـ username ده اتاخد قبل كده، اختار username تاني',
                        key: const ValueKey('cloudUsernameAvailability'),
                        style: TextStyle(
                          color: _usernameAvailable!
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      key: const ValueKey('cloudPhoneField'),
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Phone (Egypt, e.g. 01xxxxxxxxx)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const ValueKey('cloudSignupEmailField'),
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const ValueKey('cloudPasswordField'),
                      controller: _passwordCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Password (6+ characters)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (state.busy)
                      const CircularProgressIndicator()
                    else ...[
                      GlassButton(
                        key: const ValueKey('cloudSignUpButton'),
                        label: 'Create account',
                        icon: Icons.person_add_rounded,
                        onPressed: _submitSignUp,
                      ),
                      const SizedBox(height: 12),
                      GlassButton(
                        key: const ValueKey('cloudGoogleSignUpButton'),
                        label: 'Sign up with Google',
                        icon: Icons.account_circle_rounded,
                        primary: false,
                        onPressed: _submitGoogleSignUp,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Use one sign-in method per account: a Google '
                        'login is a separate account from an Email / '
                        'Password login with the same email.',
                      ),
                    ],
                    if (errorText != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        errorText,
                        key: const ValueKey('cloudErrorText'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              TextButton(
                onPressed: () =>
                    setState(() => _view = _AccountView.choice),
                child: const Text('Back to account choices'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _submitSignIn() async {
    final notifier = ref.read(cloudAccountProvider.notifier);
    final ok = await notifier.signInWithIdentifier(
      identifier: _identifierCtrl.text.trim(),
      password: _passwordCtrl.text,
    );
    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Signed in')),
      );
      await _maybeOfferMigration();
      unawaited(_backfillRetention());
      unawaited(_syncOnLogin());
    }
  }

  Future<void> _submitGoogle() async {
    final notifier = ref.read(cloudAccountProvider.notifier);
    final ok = await notifier.signInWithGoogle();
    if (ok &&
        mounted &&
        ref.read(cloudAccountProvider).account != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Signed in')),
      );
      await _maybeOfferMigration();
      unawaited(_backfillRetention());
      unawaited(_syncOnLogin());
    }
  }

  Future<void> _submitSignUp() async {
    final username = _usernameCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (username.isEmpty) {
      setState(() => _formError = 'Enter a username.');
      return;
    }
    if (!isValidEgyptPhone(phone)) {
      setState(
        () => _formError = 'Enter a valid Egyptian mobile number.',
      );
      return;
    }
    if (!email.contains('@')) {
      setState(() => _formError = 'Enter a valid email.');
      return;
    }
    if (password.length < 6) {
      setState(() => _formError = 'Password must be 6+ characters.');
      return;
    }
    setState(() => _formError = null);
    final notifier = ref.read(cloudAccountProvider.notifier);
    final ok = await notifier.signUp(
      email: email,
      password: password,
      username: username,
      phone: phone,
    );
    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Account created')),
      );
      await _maybeOfferMigration();
      unawaited(_backfillRetention());
      unawaited(_syncOnLogin());
    }
  }

  Future<void> _submitGoogleSignUp() async {
    final notifier = ref.read(cloudAccountProvider.notifier);
    final start = await notifier.beginGoogleSignUp();
    if (!mounted || start == null || start.cancelled) return;
    if (start.account != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Signed in')),
      );
      await _maybeOfferMigration();
      unawaited(_backfillRetention());
      unawaited(_syncOnLogin());
      return;
    }
    setState(() {
      _formError = null;
      _view = _AccountView.googleSignUp;
    });
  }

  Future<void> _submitGoogleComplete() async {
    final username = _usernameCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    if (username.isEmpty) {
      setState(() => _formError = 'Enter a username.');
      return;
    }
    if (!isValidEgyptPhone(phone)) {
      setState(
        () => _formError = 'Enter a valid Egyptian mobile number.',
      );
      return;
    }
    setState(() => _formError = null);
    final notifier = ref.read(cloudAccountProvider.notifier);
    final ok = await notifier.completeGoogleSignUp(
      username: username,
      phone: phone,
    );
    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Account created')),
      );
      await _maybeOfferMigration();
      unawaited(_backfillRetention());
      unawaited(_syncOnLogin());
    }
  }

  /// First-login migration offer for upgraders: local Hive data
  /// exists and this account has never migrated it. Shown ONCE per
  /// sign-in (and never again once the marker is set).
  Future<void> _maybeOfferMigration() async {
    if (_migrationOffered || !mounted) return;
    _migrationOffered = true;
    final account = ref.read(cloudAccountProvider).account;
    if (account == null) return;
    final db = ref.read(databaseServiceProvider);
    if (db.settings.cloudMigratedUid == account.uid) return;
    final settings = ref.read(settingsProvider);
    final data = buildLocalMigrationData(db, settings, account.uid);
    if (data.summaries.isEmpty && data.orders.isEmpty) return;
    if (!mounted) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => GlassAlertDialog(
        title: const Text('Upload your local data?'),
        content: Text(
          'Found ${data.summaries.length} days of local data on this '
          'device. Upload it to your cloud account so it syncs and '
          'the manager can see it? This happens only once.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Not now'),
          ),
          TextButton(
            key: const ValueKey('cloudMigrationAccept'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Upload'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    final sync = ref.read(cloudSyncServiceProvider);
    final done = await sync.migrateLocalDataOnce(
      uid: account.uid,
      alreadyMigratedUid: db.settings.cloudMigratedUid,
      localSummaries: data.summaries,
      localOrders: data.orders,
      markMigrated: (uid) async {
        final s = db.settings;
        s.cloudMigratedUid = uid;
        await db.saveSettings(s);
      },
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            done ? 'Local data uploaded' : 'Upload skipped',
          ),
        ),
      );
    }
  }

  /// v27.35 retention backfill (fire-and-forget, never blocks sign-in):
  /// build this device's local week summaries and hand them to the
  /// sync service, which writes each week's permanent rollup FIRST
  /// and only then stamps expireAt on that week's cloud detail docs.
  /// Errors are swallowed: a missed backfill only delays expiry, it
  /// can never corrupt a total, and the next sign-in retries it.
  Future<void> _backfillRetention() async {
    try {
      final account = ref.read(cloudAccountProvider).account;
      if (account == null) return;
      final db = ref.read(databaseServiceProvider);
      final settings = ref.read(settingsProvider);
      final data = buildLocalMigrationData(db, settings, account.uid);
      if (data.summaries.isEmpty) return;
      await ref.read(cloudSyncServiceProvider).backfillWeekRollups(
            uid: account.uid,
            localSummaries: data.summaries,
          );
    } catch (_) {}
  }

  /// v27.35 download-on-login (fire-and-forget, never blocks sign-in):
  /// same sync as the manual button, quiet unless something actually
  /// changed or it failed — the driver learns about a manager edit
  /// on his next login without having to remember a button.
  Future<void> _syncOnLogin() async {
    await _runSync(silent: true);
  }

  /// Manual sync (button) or login sync ([silent]): flush pending
  /// local uploads first, download the driver's cloud days, apply
  /// them to local Hive with newer-wins, then report the result in
  /// plain language. A manual tap ALWAYS reports (updated, up to
  /// date, or failed); a login sync reports only changes/failures.
  /// v27.35 payout save: local validation first (same rules as the
  /// backend), then the backend write. On success the account state
  /// already carries the saved prefs (see the notifier), so the form
  /// shows them at once.
  Future<void> _savePayout() async {
    if (_payoutSaving) return;
    final error = validatePayoutPrefs(
      method: _payoutMethod,
      number: _payoutNumberCtrl.text,
      name: _payoutNameCtrl.text,
    );
    if (error != null) {
      setState(() => _payoutError = error);
      return;
    }
    setState(() {
      _payoutSaving = true;
      _payoutError = null;
    });
    try {
      final ok =
          await ref.read(cloudAccountProvider.notifier).updatePayoutPrefs(
                method: _payoutMethod,
                number: _payoutNumberCtrl.text,
                name: _payoutNameCtrl.text,
              );
      if (!mounted) return;
      if (ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Payout preferences saved'),
          ),
        );
      } else {
        setState(
          () => _payoutError = ref
              .read(cloudAccountProvider)
              .error
              ?.replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _payoutSaving = false);
    }
  }

  Future<void> _runSync({bool silent = false}) async {
    if (_syncing) return;
    setState(() => _syncing = true);
    try {
      final account = ref.read(cloudAccountProvider).account;
      final db = ref.read(databaseServiceProvider);
      final result = await runDriverSync(
        account: account,
        sync: ref.read(cloudSyncServiceProvider),
        db: db,
      );
      if (!mounted) return;
      if (!result.succeeded) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Sync failed: ${result.error}')),
        );
        return;
      }
      if (result.changedDays > 0) {
        bumpDataVersion(ref);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Synced: ${result.changedDays} day(s) updated from cloud',
            ),
          ),
        );
      } else if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Already up to date')),
        );
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<void> _confirmSignOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => GlassAlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'You will return to the account-choice screen. Your '
          'cloud session ends and the next account cannot see '
          'your downloaded data.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const ValueKey('cloudSignOutConfirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await ref.read(cloudAccountProvider.notifier).signOut();
    }
  }

  Future<void> _changeUsernameDialog(BuildContext context) async {
    final ctrl = TextEditingController();
    String? error;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => GlassAlertDialog(
          title: const Text('Change username'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const ValueKey('cloudChangeUsernameField'),
                controller: ctrl,
                decoration: const InputDecoration(
                  labelText: 'New username',
                  border: OutlineInputBorder(),
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(
                  error!.replaceFirst('Exception: ', ''),
                  style: TextStyle(
                    color: Theme.of(ctx).colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              key: const ValueKey('cloudChangeUsernameSave'),
              onPressed: () async {
                final ok = await ref
                    .read(cloudAccountProvider.notifier)
                    .changeUsername(ctrl.text.trim());
                if (!ctx.mounted) return;
                if (ok) {
                  Navigator.pop(ctx, true);
                } else {
                  setDialogState(() {
                    error = ref.read(cloudAccountProvider).error;
                  });
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Username changed')),
      );
    }
  }

  Future<void> _changePasswordDialog(BuildContext context) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (ctx) => const _ChangePasswordDialog(),
    );
    if (changed == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password changed')),
      );
    }
  }

  Future<void> _forgotDialog(BuildContext context) async {
    final emailCtrl = TextEditingController();
    String? result;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => GlassAlertDialog(
          title: const Text('Forget password or username'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const ValueKey('cloudForgotEmailField'),
                controller: emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Account email',
                  border: OutlineInputBorder(),
                ),
              ),
              if (result != null) ...[
                const SizedBox(height: 8),
                Text(
                  result!,
                  key: const ValueKey('cloudForgotResult'),
                ),
              ],
              const SizedBox(height: 4),
              const Text(
                'Phone-OTP reset is not available: resetting a '
                'password from a phone number alone is not secure '
                'without a backend service. Use the email link, or '
                'change your password while signed in.',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
            TextButton(
              key: const ValueKey('cloudForgotUsernameButton'),
              onPressed: () async {
                final name = await ref
                    .read(cloudAccountProvider.notifier)
                    .lookupUsernameByEmail(emailCtrl.text.trim());
                if (ctx.mounted) {
                  setDialogState(() {
                    result = name == null
                        ? 'No account found for this email.'
                        : 'Your username is: $name';
                  });
                }
              },
              child: const Text('Show my username'),
            ),
            TextButton(
              key: const ValueKey('cloudForgotResetButton'),
              onPressed: () async {
                final ok = await ref
                    .read(cloudAccountProvider.notifier)
                    .sendPasswordReset(emailCtrl.text.trim());
                if (ctx.mounted) {
                  setDialogState(() {
                    result = ok
                        ? 'Reset link sent to ${emailCtrl.text.trim()}'
                        : 'Could not send reset link.';
                  });
                }
              },
              child: const Text('Send reset link'),
            ),
          ],
        ),
      ),
    );
    emailCtrl.dispose();
  }
}

/// Shared current + new password form, used by the forced-change
/// gate and by the signed-in change-password dialog.
class _ChangePasswordForm extends ConsumerStatefulWidget {
  const _ChangePasswordForm({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  ConsumerState<_ChangePasswordForm> createState() =>
      _ChangePasswordFormState();
}

class _ChangePasswordFormState extends ConsumerState<_ChangePasswordForm> {
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        children: [
          TextField(
            key: const ValueKey('cloudChangeCurrentPasswordField'),
            controller: _currentCtrl,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Current password',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('cloudChangeNewPasswordField'),
            controller: _newCtrl,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'New password (6+ characters)',
              border: OutlineInputBorder(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (_busy)
            const CircularProgressIndicator()
          else
            GlassButton(
              key: const ValueKey('cloudChangePasswordSave'),
              label: 'Change password',
              icon: Icons.lock_rounded,
              onPressed: () async {
                if (_newCtrl.text.length < 6) {
                  setState(
                    () => _error = 'New password must be 6+ characters.',
                  );
                  return;
                }
                setState(() {
                  _error = null;
                  _busy = true;
                });
                final ok = await ref
                    .read(cloudAccountProvider.notifier)
                    .changePassword(
                      currentPassword: _currentCtrl.text,
                      newPassword: _newCtrl.text,
                    );
                if (!mounted) return;
                setState(() => _busy = false);
                if (ok) {
                  widget.onDone();
                } else {
                  setState(() {
                    _error = ref
                        .read(cloudAccountProvider)
                        .error
                        ?.replaceFirst('Exception: ', '');
                  });
                }
              },
            ),
        ],
      ),
    );
  }
}

class _ChangePasswordDialog extends StatelessWidget {
  const _ChangePasswordDialog();

  @override
  Widget build(BuildContext context) {
    return GlassAlertDialog(
      title: const Text('Change password'),
      content: _ChangePasswordForm(
        onDone: () => Navigator.pop(context, true),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
