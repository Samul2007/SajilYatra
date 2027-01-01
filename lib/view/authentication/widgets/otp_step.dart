import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:otp_text_field/otp_field.dart';
import 'package:otp_text_field/otp_field_style.dart';
import 'package:otp_text_field/style.dart';
import 'package:sajilyatra/constants/app_colors.dart';
import 'package:sajilyatra/l10n/app_language.dart';
import 'package:sajilyatra/repository/otp_repo.dart';
import 'package:sajilyatra/repository/otp_service.dart';

/// "Enter the code we sent you": sends a code to [phone] when it appears, and
/// calls [onVerified] once the right code is entered. Used by login and register.
class OtpStep extends StatefulWidget {
  final String phone;
  final Future<void> Function() onVerified;
  final VoidCallback onChangeNumber;
  final String? message; // a translation key shown as a notice, e.g. fingerprint fallback
  final OtpProvider? provider; // tests pass a fake one

  const OtpStep({
    super.key,
    required this.phone,
    required this.onVerified,
    required this.onChangeNumber,
    this.message,
    this.provider,
  });

  @override
  State<OtpStep> createState() => _OtpStepState();
}

class _OtpStepState extends State<OtpStep> {
  String _code = '';
  int _sends = 0;
  late final OtpProvider _provider = widget.provider ?? OtpProvider.current();

  bool _sent = false; // a code has been sent (or is being sent)
  String? _demoCode; // set when the code could not be texted, so it is shown on screen
  String? _error; // a key into the translation table
  int _wait = 0; // seconds until "Resend code" works
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _sendCode();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _sendCode() async {
    _timer?.cancel();
    setState(() {
      _sent = false;
      _demoCode = null;
      _error = null;
      _code = '';
      _sends++;
    });
    final demo = await _provider.send(widget.phone);
    if (!mounted) return;
    setState(() {
      _sent = true;
      _demoCode = demo;
      _wait = _provider.resendWaitSeconds;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _wait = _provider.resendWaitSeconds);
    });
  }

  Future<void> _verify() async {
    final result = await _provider.verify(widget.phone, _code);
    if (result == OtpResult.ok) return widget.onVerified();
    if (!mounted) return;
    setState(() => _error = switch (result) {
          OtpResult.wrong => 'Wrong code. Try again.',
          OtpResult.expired => 'This code has expired. Request a new one.',
          _ => 'Request a new code.',
        });
  }

  @override
  Widget build(BuildContext context) {
    final notice = _error ?? widget.message;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: kCardActive,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: kAccent, width: 1.5),
          ),
          child: Text(
              !_sent
                  ? context.tr('Sending the code...')
                  : _demoCode == null
                      ? context.tr('We sent a 6-digit code to {} by SMS.', [widget.phone])
                      : context.tr(
                          'Demo SMS: your Sajil Yatra code is {} (valid for 5 minutes)',
                          [_demoCode!]),
              style:
                  const TextStyle(color: kText, fontWeight: FontWeight.w600)),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, box) => OTPTextField(
            key: ValueKey(_sends), // a new code starts with empty boxes
            length: 6,
            width: box.maxWidth,
            fieldWidth: (box.maxWidth - 40) / 6,
            fieldStyle: FieldStyle.box,
            outlineBorderRadius: 12,
            contentPadding: const EdgeInsets.symmetric(vertical: 16),
            otpFieldStyle: OtpFieldStyle(
              backgroundColor: kCard,
              enabledBorderColor: kBorder,
              focusBorderColor: kViolet,
              borderColor: kBorder,
            ),
            style: const TextStyle(
                color: kText, fontSize: 18, fontWeight: FontWeight.w700),
            inputFormatter: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (code) => _code = code,
          ),
        ),
        if (notice != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(context.tr(notice),
                style: TextStyle(color: Colors.red.shade700)),
          ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 54,
          child: ElevatedButton(
            onPressed: _verify,
            style: ElevatedButton.styleFrom(
              backgroundColor: kAccent,
              foregroundColor: kOnAccent,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28)),
            ),
            child: Text(context.tr('Verify'),
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700)),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: widget.onChangeNumber,
              child: Text(context.tr('Change number')),
            ),
            _wait > 0
                ? Text(context.tr('Resend code in {}s', [_wait]),
                    style: const TextStyle(color: kMuted))
                : TextButton(
                    onPressed: _sendCode,
                    child: Text(context.tr('Resend code'))),
          ],
        ),
      ],
    );
  }
}
