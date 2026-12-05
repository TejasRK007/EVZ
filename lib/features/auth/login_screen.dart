import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:terron/core/theme/app_theme.dart';
import 'package:terron/core/widgets/terron_widgets.dart';
import 'package:terron/core/services/firebase_service.dart';
import 'package:terron/core/state/terron_state.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController(text: 'john.kamau@terron.io');
  final _passwordController = TextEditingController(text: 'password123');
  bool _obscurePassword = true;
  bool _isLoading = false;
  late AnimationController _animController;
  late Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _fadeAnim = CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _animController.forward();
  }

  @override
  void dispose() {
    _animController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    await FirebaseService.instance.smartSignIn(
      email: _emailController.text.trim(),
      password: _passwordController.text,
    );
    await TerronState.instance.loadFarmsFromFirestore();

    if (mounted) {
      setState(() => _isLoading = false);
      context.go('/dashboard');
    }
  }

  void _handleGoogleSignIn() async {
    setState(() => _isLoading = true);
    await FirebaseService.instance.signInWithGoogleFast(
      email: _emailController.text.trim().isNotEmpty ? _emailController.text.trim() : 'john.kamau@terron.io',
    );
    await TerronState.instance.loadFarmsFromFirestore();
    if (mounted) {
      setState(() => _isLoading = false);
      context.go('/dashboard');
    }
  }

  void _fillAccount(String email, String pass) {
    setState(() {
      _emailController.text = email;
      _passwordController.text = pass;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TerronColors.darkBg,
      body: Stack(
        children: [
          // Ambient Glow Background
          Positioned(
            top: -80,
            right: -80,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  TerronColors.emerald.withValues(alpha: 0.25),
                  Colors.transparent,
                ]),
              ),
            ),
          ),
          Positioned(
            bottom: -60,
            left: -60,
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  TerronColors.teal.withValues(alpha: 0.2),
                  Colors.transparent,
                ]),
              ),
            ),
          ),

          // Main content
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: FadeTransition(
                opacity: _fadeAnim,
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 28),

                      // Logo & Fast Demo Badge
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [TerronColors.emerald, TerronColors.teal],
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.agriculture_rounded, color: Colors.white, size: 24),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            'TERRON',
                            style: GoogleFonts.poppins(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: TerronColors.textPrimary,
                              letterSpacing: 4,
                            ),
                          ),
                          const Spacer(),
                          GestureDetector(
                            onTap: _handleGoogleSignIn,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: TerronColors.mint.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: TerronColors.mint.withValues(alpha: 0.3)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: const [
                                  Icon(Icons.bolt_rounded, size: 14, color: TerronColors.mint),
                                  SizedBox(width: 4),
                                  Text(
                                    '1-Tap Demo',
                                    style: TextStyle(color: TerronColors.mint, fontSize: 11, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 36),

                      Text(
                        'Welcome back',
                        style: Theme.of(context).textTheme.displayMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Sign in to access your farm intelligence platform',
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 28),

                      // Quick Account Chips
                      const Text(
                        'Quick Account Switcher',
                        style: TextStyle(color: TerronColors.textSecondary, fontSize: 11, fontWeight: FontWeight.w500),
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _accountChip('👨‍🌾 Farmer (John)', 'john.kamau@terron.io', 'password123'),
                            const SizedBox(width: 8),
                            _accountChip('🛡️ EUDR Inspector', 'auditor.nyeri@terron.io', 'pass12345'),
                            const SizedBox(width: 8),
                            _accountChip('🌱 Carbon Analyst', 'carbon.lead@terron.io', 'pass12345'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Email field
                      TerronTextField(
                        label: 'Email Address',
                        hint: 'you@example.com',
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        prefixIcon: const Icon(Icons.email_outlined, color: TerronColors.textMuted, size: 18),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Email is required';
                          if (!v.contains('@')) return 'Enter a valid email';
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),

                      // Password field
                      TerronTextField(
                        label: 'Password',
                        hint: '••••••••',
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        prefixIcon: const Icon(Icons.lock_outline, color: TerronColors.textMuted, size: 18),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                            color: TerronColors.textMuted,
                            size: 18,
                          ),
                          onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                        ),
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'Password is required';
                          if (v.length < 4) return 'Minimum 4 characters';
                          return null;
                        },
                      ),
                      const SizedBox(height: 10),

                      // Forgot password
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () => context.push('/forgot-password'),
                          child: const Text(
                            'Forgot Password?',
                            style: TextStyle(color: TerronColors.mint, fontSize: 13),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Sign In Button
                      TerronButton(
                        label: 'Sign In',
                        onPressed: _handleLogin,
                        isLoading: _isLoading,
                        icon: Icons.login_rounded,
                      ),
                      const SizedBox(height: 16),

                      // Divider
                      Row(
                        children: [
                          const Expanded(child: Divider(color: TerronColors.darkBorder)),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Text('or', style: TextStyle(color: TerronColors.textMuted, fontSize: 13)),
                          ),
                          const Expanded(child: Divider(color: TerronColors.darkBorder)),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Google Sign In
                      TerronButton(
                        label: 'Continue with Google',
                        onPressed: _handleGoogleSignIn,
                        isOutlined: true,
                        icon: Icons.g_mobiledata_rounded,
                      ),
                      const SizedBox(height: 28),

                      Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              "Don't have an account? ",
                              style: TextStyle(color: TerronColors.textSecondary, fontSize: 13),
                            ),
                            GestureDetector(
                              onTap: () => context.push('/register'),
                              child: const Text(
                                'Sign Up',
                                style: TextStyle(
                                  color: TerronColors.mint,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 32),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _accountChip(String title, String email, String pass) {
    final isSelected = _emailController.text == email;
    return GestureDetector(
      onTap: () => _fillAccount(email, pass),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? TerronColors.emerald.withValues(alpha: 0.2) : TerronColors.darkSurface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? TerronColors.mint : TerronColors.darkBorder,
          ),
        ),
        child: Text(
          title,
          style: TextStyle(
            color: isSelected ? TerronColors.mint : TerronColors.textSecondary,
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}
