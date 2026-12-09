import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/cravelab_app_bar.dart';

class RegisterScreen extends StatefulWidget {
  final AuthProvider authProvider;

  const RegisterScreen({super.key, required this.authProvider});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _referralController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _pdpaConsent = false;

  String _password = '';

  // Password validation
  bool get _validLength => _password.length >= 6 && _password.length <= 8;

  bool get _hasUppercase => RegExp(r'[A-Z]').hasMatch(_password);

  bool get _hasNumber => RegExp(r'[0-9]').hasMatch(_password);

  bool get _hasSpecialCharacter =>
      RegExp(r'[!@#$%^&*(),.?":{}|<>_+\-=/\\~`;\[\]]').hasMatch(_password);

  bool get _hasNoSpaces =>
      _password.isNotEmpty && !RegExp(r'\s').hasMatch(_password);

  bool get _validPassword =>
      _validLength &&
      _hasUppercase &&
      _hasNumber &&
      _hasSpecialCharacter &&
      _hasNoSpaces;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _referralController.dispose();
    super.dispose();
  }

  // Submit registration
  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) return;

    if (!_pdpaConsent) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please accept the PDPA consent.'),
          backgroundColor: AppColors.terracotta,
        ),
      );
      return;
    }

    final success = await widget.authProvider.register(
      fullName: _nameController.text,
      email: _emailController.text,
      phoneNumber: _phoneController.text,
      password: _passwordController.text,
      pdpaConsent: _pdpaConsent,
      referralCode: _referralController.text,
    );

    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Registration successful! Please log in.'),
          backgroundColor: AppColors.matcha,
        ),
      );

      Navigator.of(context).pushNamedAndRemoveUntil('/login', (route) => false);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.authProvider.errorMessage ?? 'Registration failed.',
          ),
          backgroundColor: AppColors.terracotta,
        ),
      );
    }
  }

  // Password requirement indicator
  Widget _passwordRule(String label, bool valid) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(
            valid ? Icons.check_circle : Icons.radio_button_unchecked,
            color: valid ? AppColors.matcha : AppColors.textMuted,
            size: 17,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: valid ? AppColors.matcha : AppColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Shared input field design
  InputDecoration _decoration(
    String label,
    IconData icon, {
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: AppColors.cream,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.sand),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.caramel, width: 2),
      ),
    );
  }

  // Welcome offer banner
  Widget _welcomeOffer() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.pinAmberBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.caramel),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.espresso,
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Text(
              'WELCOME OFFER',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 11,
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Get 20% OFF your first order',
            style: TextStyle(
              color: AppColors.espresso,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Exclusively for newly registered members.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.oat,

      // Shared CraveLab navigation bar
      appBar: const CraveLabAppBar(subtitle: 'Registration'),

      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Card(
              color: AppColors.cream,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: AppColors.sand),
              ),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(
                        Icons.person_add_alt_1,
                        size: 48,
                        color: AppColors.caramel,
                      ),

                      const SizedBox(height: 12),

                      const Text(
                        'CREATE ACCOUNT',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          color: AppColors.espresso,
                        ),
                      ),

                      const SizedBox(height: 8),

                      const Text(
                        'Become a CraveLab member',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.textMuted),
                      ),

                      const SizedBox(height: 24),

                      _welcomeOffer(),

                      const SizedBox(height: 24),

                      // Full name
                      TextFormField(
                        controller: _nameController,
                        decoration: _decoration(
                          'Full Name',
                          Icons.person_outline,
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Please enter your full name.';
                          }

                          if (value.trim().length > 100) {
                            return 'Name must not exceed 100 characters.';
                          }

                          return null;
                        },
                      ),

                      const SizedBox(height: 16),

                      // Email address
                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: _decoration(
                          'Email Address',
                          Icons.email_outlined,
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Please enter your email.';
                          }

                          if (value.trim().length > 120 ||
                              !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                  .hasMatch(value.trim())) {
                            return 'Please enter a valid email.';
                          }

                          return null;
                        },
                      ),

                      const SizedBox(height: 16),

                      // Phone number
                      TextFormField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        decoration: _decoration(
                          'Phone Number',
                          Icons.phone_outlined,
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Please enter your phone number.';
                          }

                          if (!RegExp(r'^[0-9]{10,11}$')
                              .hasMatch(value.trim())) {
                            return 'Enter 10 or 11 digits only.';
                          }

                          return null;
                        },
                      ),

                      const SizedBox(height: 16),

                      // Password
                      TextFormField(
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        enableSuggestions: false,
                        autocorrect: false,
                        onChanged: (value) {
                          setState(() {
                            _password = value;
                          });
                        },
                        decoration: _decoration(
                          'Password',
                          Icons.lock_outline,
                          suffixIcon: IconButton(
                            tooltip: _obscurePassword
                                ? 'Show password'
                                : 'Hide password',
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                            ),
                            onPressed: () {
                              setState(() {
                                _obscurePassword = !_obscurePassword;
                              });
                            },
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Please enter a password.';
                          }

                          if (!_validPassword) {
                            return 'Password does not meet the requirements.';
                          }

                          return null;
                        },
                      ),

                      const SizedBox(height: 12),

                      // Live password validation
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.oat,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.sand),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Password requirements',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: AppColors.espresso,
                              ),
                            ),

                            const SizedBox(height: 6),

                            _passwordRule('6–8 characters', _validLength),

                            _passwordRule(
                              'At least one uppercase letter',
                              _hasUppercase,
                            ),

                            _passwordRule('At least one number', _hasNumber),

                            _passwordRule(
                              'At least one special character',
                              _hasSpecialCharacter,
                            ),

                            _passwordRule('No spaces', _hasNoSpaces),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Confirm password
                      TextFormField(
                        controller: _confirmPasswordController,
                        obscureText: _obscureConfirmPassword,
                        enableSuggestions: false,
                        autocorrect: false,
                        decoration: _decoration(
                          'Confirm Password',
                          Icons.lock_outline,
                          suffixIcon: IconButton(
                            tooltip: _obscureConfirmPassword
                                ? 'Show password'
                                : 'Hide password',
                            icon: Icon(
                              _obscureConfirmPassword
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                            ),
                            onPressed: () {
                              setState(() {
                                _obscureConfirmPassword =
                                    !_obscureConfirmPassword;
                              });
                            },
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Please confirm your password.';
                          }

                          if (value != _passwordController.text) {
                            return 'Passwords do not match.';
                          }

                          return null;
                        },
                      ),

                      const SizedBox(height: 16),

                      // Optional referral code
                      TextFormField(
                        controller: _referralController,
                        maxLength: 20,
                        decoration: _decoration(
                          'Referral Code (Optional)',
                          Icons.card_giftcard,
                        ),
                      ),

                      // PDPA consent
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: _pdpaConsent,
                        activeColor: AppColors.espresso,
                        title: const Text(
                          'I consent to the collection and processing of my personal data under PDPA.',
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.espresso,
                          ),
                        ),
                        onChanged: (value) {
                          setState(() {
                            _pdpaConsent = value ?? false;
                          });
                        },
                      ),

                      const SizedBox(height: 20),

                      // Register button
                      ListenableBuilder(
                        listenable: widget.authProvider,
                        builder: (context, child) {
                          return ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.espresso,
                              foregroundColor: Colors.white,
                              minimumSize: const Size.fromHeight(48),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: widget.authProvider.isLoading
                                ? null
                                : _register,
                            child: widget.authProvider.isLoading
                                ? const SizedBox(
                                    height: 22,
                                    width: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text(
                                    'REGISTER',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                          );
                        },
                      ),

                      const SizedBox(height: 12),

                      // Return to login screen
                      TextButton(
                        onPressed: () {
                          Navigator.of(
                            context,
                          ).pushNamedAndRemoveUntil('/login', (route) => false);
                        },
                        child: const Text.rich(
                          TextSpan(
                            text: 'Already have an account? ',
                            style: TextStyle(color: AppColors.textMuted),
                            children: [
                              TextSpan(
                                text: 'Login',
                                style: TextStyle(
                                  color: AppColors.caramel,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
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
      ),
    );
  }
}
