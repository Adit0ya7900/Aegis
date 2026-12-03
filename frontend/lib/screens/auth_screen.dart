import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';
import '../services/location_service.dart';
import '../theme/aegis_theme.dart';
import '../widgets/calm_aurora_background.dart';
import '../widgets/calm_motion.dart';

class AuthScreen extends StatefulWidget {
  final ApiService api;
  final LocationService locationService;
  final VoidCallback onAuthenticated;

  const AuthScreen({
    super.key,
    required this.api,
    required this.locationService,
    required this.onAuthenticated,
  });

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  bool _isRegister = true;
  bool _otpSent = false;
  bool _otpVerified = false;
  bool _loading = false;
  bool _obscurePassword = true;
  String _selectedRole = 'community_member';
  String? _devOtpHint;
  String? _smtpPreviewUrl;
  String? _error;
  Timer? _resendTimer;
  int _resendSecondsRemaining = 0;

  @override
  void dispose() {
    _resendTimer?.cancel();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  void _startResendCooldown(int seconds) {
    _resendTimer?.cancel();
    setState(() => _resendSecondsRemaining = seconds > 0 ? seconds : 60);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSecondsRemaining <= 1) {
        timer.cancel();
        setState(() => _resendSecondsRemaining = 0);
      } else {
        setState(() => _resendSecondsRemaining -= 1);
      }
    });
  }

  Future<void> _configureServerUrl() async {
    final ctrl = TextEditingController(text: widget.api.baseUrl);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Backend Server URL'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            hintText: 'http://192.168.1.10:4000',
            labelText: 'Node.js API URL',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved != null && saved.trim().isNotEmpty) {
      await widget.api.setBaseUrl(saved);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Server URL set to ${widget.api.baseUrl}')),
        );
      }
    }
  }

  Future<void> _loginAsAdmin() async {
    setState(() {
      _isRegister = false;
      _emailCtrl.text = 'admin';
      _passwordCtrl.text = 'admin';
      _loading = true;
      _error = null;
    });
    try {
      await widget.api.login(email: 'admin', password: 'admin');
      widget.onAuthenticated();
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendOtp() async {
    if (_resendSecondsRemaining > 0) return;
    if (!_otpSent && !_formKey.currentState!.validate()) return;
    if (_otpSent &&
        (!_emailCtrl.text.contains('@') || !_emailCtrl.text.contains('.'))) {
      setState(() => _error = 'Enter a valid email ID');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _otpVerified = false;
      _otpCtrl.clear();
    });
    try {
      final res = await widget.api.sendRegistrationOtp(_emailCtrl.text);
      if (!mounted) return;
      setState(() {
        _otpSent = true;
        _devOtpHint = res.devOtp;
        _smtpPreviewUrl = res.previewUrl;
      });
      _startResendCooldown(res.resendCooldownSeconds);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.devOtp != null
                ? 'OTP sent (${res.deliveredVia})! Code: ${res.devOtp}'
                : res.message,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.retryAfterSeconds != null) {
        setState(() {
          _otpSent = true;
          _error = e.message;
        });
        _startResendCooldown(e.retryAfterSeconds!);
      } else {
        setState(() => _error = e.toString());
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _verifyOtpOnly() async {
    final code = _otpCtrl.text.trim();
    if (code.length != 6) {
      setState(() => _error = 'Enter the 6-digit OTP first.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final ok = await widget.api.verifyRegistrationOtp(
        email: _emailCtrl.text,
        otp: code,
      );
      if (!mounted) return;
      setState(() => _otpVerified = ok);
      if (ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Email OTP verified! Tap Create Account.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_isRegister && !_otpSent) {
      await _sendOtp();
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      if (_isRegister) {
        double? lat;
        double? lon;
        try {
          final gps = await widget.locationService.getCurrentGpsLocation();
          lat = gps.latitude;
          lon = gps.longitude;
        } catch (_) {}

        await widget.api.register(
          email: _emailCtrl.text,
          password: _passwordCtrl.text,
          fullName: _nameCtrl.text,
          otp: _otpCtrl.text,
          phone: _phoneCtrl.text,
          role: _selectedRole,
          latitude: lat,
          longitude: lon,
        );
      } else {
        await widget.api.login(
          email: _emailCtrl.text,
          password: _passwordCtrl.text,
        );
      }
      widget.onAuthenticated();
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: CalmAuroraBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CalmFadeSlide(
                      index: 0,
                      child: Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          gradient: AegisTheme.heroGradient,
                          borderRadius: BorderRadius.circular(28),
                          boxShadow: [
                            BoxShadow(
                              color: AegisTheme.primaryGreen.withValues(alpha: 0.24),
                              blurRadius: 24,
                              offset: const Offset(0, 12),
                            ),
                          ],
                        ),
                        child: Stack(
                          children: [
                            Positioned(
                              right: -28,
                              top: -28,
                              child: Container(
                                width: 136,
                                height: 136,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white.withValues(alpha: 0.08),
                                ),
                              ),
                            ),
                            Positioned(
                              right: 36,
                              bottom: -44,
                              child: Container(
                                width: 100,
                                height: 100,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white.withValues(alpha: 0.06),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(22),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      BreathePulse(
                                        child: Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: Colors.white
                                                .withValues(alpha: 0.18),
                                            borderRadius:
                                                BorderRadius.circular(18),
                                            border: Border.all(
                                              color: Colors.white
                                                  .withValues(alpha: 0.28),
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.health_and_safety_rounded,
                                            color: Colors.white,
                                            size: 32,
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Configure Backend URL',
                                        onPressed: _configureServerUrl,
                                        icon: const Icon(
                                          Icons.settings_ethernet_rounded,
                                          color: Colors.white70,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 16),
                                  const Text(
                                    'Aegis',
                                    style: TextStyle(
                                      fontSize: 34,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                      letterSpacing: -0.6,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'A calm community sanctuary network. Connect with trusted helpers within 5 km via live GPS, voice/video SOS & Care Guide.',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      color: Colors.white70,
                                      height: 1.45,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  const Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      _FeatureBadge(
                                        icon: Icons.radar_rounded,
                                        label: '5 km GPS Radar',
                                      ),
                                      _FeatureBadge(
                                        icon: Icons.mic_rounded,
                                        label: 'Audio & Video SOS',
                                      ),
                                      _FeatureBadge(
                                        icon: Icons.auto_awesome_rounded,
                                        label: 'RAG Care Guide',
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    CalmFadeSlide(
                      index: 1,
                      child: Card(
                        child: AnimatedSize(
                          duration: const Duration(milliseconds: 280),
                          curve: Curves.easeOutCubic,
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                          SegmentedButton<bool>(
                            segments: const [
                              ButtonSegment(
                                value: true,
                                label: Text('Register via Email'),
                              ),
                              ButtonSegment(value: false, label: Text('Sign In')),
                            ],
                            selected: {_isRegister},
                            onSelectionChanged: (val) {
                              _resendTimer?.cancel();
                              setState(() {
                                _isRegister = val.first;
                                _otpSent = false;
                                _otpVerified = false;
                                _resendSecondsRemaining = 0;
                                _devOtpHint = null;
                                _smtpPreviewUrl = null;
                                _otpCtrl.clear();
                                _error = null;
                              });
                            },
                          ),
                          const SizedBox(height: 18),
                          Form(
                            key: _formKey,
                            child: Column(
                              children: [
                                if (_isRegister) ...[
                                  TextFormField(
                                    controller: _nameCtrl,
                                    textInputAction: TextInputAction.next,
                                    decoration: const InputDecoration(
                                      labelText: 'Full Name',
                                      prefixIcon: Icon(Icons.person_outline_rounded),
                                    ),
                                    validator: (v) =>
                                        (v == null || v.trim().length < 2)
                                            ? 'Enter your full name'
                                            : null,
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                TextFormField(
                                  controller: _emailCtrl,
                                  keyboardType: TextInputType.emailAddress,
                                  textInputAction: TextInputAction.next,
                                  decoration: InputDecoration(
                                    labelText: _isRegister
                                        ? 'Email ID'
                                        : 'Email ID or Username',
                                    prefixIcon: const Icon(Icons.email_outlined),
                                  ),
                                  validator: (v) {
                                    final trimmed = v?.trim() ?? '';
                                    if (trimmed.isEmpty) {
                                      return _isRegister
                                          ? 'Enter a valid email ID'
                                          : 'Enter your email ID or username';
                                    }
                                    if (_isRegister &&
                                        (!trimmed.contains('@') ||
                                            !trimmed.contains('.'))) {
                                      return 'Enter a valid email ID';
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _passwordCtrl,
                                  obscureText: _obscurePassword,
                                  decoration: InputDecoration(
                                    labelText: 'Password',
                                    prefixIcon:
                                        const Icon(Icons.lock_outline_rounded),
                                    suffixIcon: IconButton(
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                      ),
                                      onPressed: () => setState(
                                        () => _obscurePassword = !_obscurePassword,
                                      ),
                                    ),
                                  ),
                                  validator: (v) {
                                    if (v == null || v.isEmpty) {
                                      return 'Enter your password';
                                    }
                                    if (_isRegister && v.length < 6) {
                                      return 'Minimum 6 characters';
                                    }
                                    return null;
                                  },
                                ),
                                if (_isRegister) ...[
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _phoneCtrl,
                                    keyboardType: TextInputType.phone,
                                    decoration: const InputDecoration(
                                      labelText: 'Phone Number (Optional)',
                                      prefixIcon: Icon(Icons.phone_outlined),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  DropdownButtonFormField<String>(
                                    initialValue: _selectedRole,
                                    decoration: const InputDecoration(
                                      labelText: 'Your Role in Aegis',
                                      prefixIcon:
                                          Icon(Icons.volunteer_activism_outlined),
                                    ),
                                    items: const [
                                      DropdownMenuItem(
                                        value: 'community_member',
                                        child: Text('Community Member'),
                                      ),
                                      DropdownMenuItem(
                                        value: 'volunteer',
                                        child: Text('Nearby Volunteer'),
                                      ),
                                      DropdownMenuItem(
                                        value: 'ngo_coordinator',
                                        child: Text('NGO Coordinator'),
                                      ),
                                    ],
                                    onChanged: (val) {
                                      if (val != null) {
                                        setState(() => _selectedRole = val);
                                      }
                                    },
                                  ),
                                  if (_otpSent) ...[
                                    const SizedBox(height: 14),
                                    Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: AegisTheme.mintTint,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              const Text(
                                                'Email OTP Verification',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  color: AegisTheme.primaryTeal,
                                                ),
                                              ),
                                              TextButton(
                                                onPressed: (_loading ||
                                                        _resendSecondsRemaining > 0)
                                                    ? null
                                                    : _sendOtp,
                                                child: Text(
                                                  _resendSecondsRemaining > 0
                                                      ? 'Resend in ${_resendSecondsRemaining}s'
                                                      : 'Resend OTP',
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (_devOtpHint != null)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                bottom: 8,
                                              ),
                                              child: SelectableText(
                                                _smtpPreviewUrl != null
                                                    ? 'Test SMTP Code: $_devOtpHint\nInbox preview: $_smtpPreviewUrl'
                                                    : 'Test Mode OTP: $_devOtpHint (add SMTP_* in backend/.env for real inbox)',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                  color: AegisTheme.primaryTeal,
                                                ),
                                              ),
                                            ),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: TextFormField(
                                                  controller: _otpCtrl,
                                                  keyboardType: TextInputType.number,
                                                  maxLength: 6,
                                                  decoration: InputDecoration(
                                                    labelText: 'Enter 6-digit OTP',
                                                    counterText: '',
                                                    prefixIcon: Icon(
                                                      _otpVerified
                                                          ? Icons.check_circle_rounded
                                                          : Icons.verified_user_outlined,
                                                      color: _otpVerified
                                                          ? AegisTheme.safeGreen
                                                          : null,
                                                    ),
                                                  ),
                                                  validator: (v) {
                                                    if (!_isRegister || !_otpSent) {
                                                      return null;
                                                    }
                                                    final code = v?.trim() ?? '';
                                                    if (code.length != 6) {
                                                      return 'Enter 6-digit OTP';
                                                    }
                                                    return null;
                                                  },
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              FilledButton.tonal(
                                                onPressed:
                                                    _loading || _otpVerified
                                                        ? null
                                                        : _verifyOtpOnly,
                                                child: Text(
                                                  _otpVerified ? 'Verified' : 'Verify',
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ],
                            ),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AegisTheme.sosCoral.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                _error!,
                                style: const TextStyle(color: AegisTheme.sosCoral),
                              ),
                            ),
                          ],
                          const SizedBox(height: 18),
                          FilledButton(
                            onPressed: _loading ? null : _submit,
                            child: _loading
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    _isRegister
                                        ? (_otpSent
                                            ? 'Verify OTP & Create Account'
                                            : 'Send Verification OTP')
                                        : 'Sign In',
                                  ),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: _loading ? null : _loginAsAdmin,
                            icon: const Icon(Icons.admin_panel_settings_outlined),
                            label: const Text('Quick Admin Login (admin / admin)'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                  ),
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

class _FeatureBadge extends StatelessWidget {
  final IconData icon;
  final String label;

  const _FeatureBadge({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
