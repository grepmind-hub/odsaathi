import 'dart:async';
import 'package:flutter/material.dart';
import 'package:odsaathi_mobile/core/network/api_client.dart';
import 'package:odsaathi_mobile/core/theme/app_theme.dart';

/// Auto-loaded 6-digit Handover OTP card with live countdown timer and
/// renew/retry action when expired (matches OdSaathi Signature Teal design).
class HandoverOtpCard extends StatefulWidget {
  const HandoverOtpCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.fetchPath,
    required this.renewPath,
    required this.regeneratePath,
    required this.codeField,
    this.semanticsId,
  });

  final String title;
  final String subtitle;
  final String fetchPath;
  final String renewPath;
  final String regeneratePath;
  final String codeField;
  final String? semanticsId;

  @override
  State<HandoverOtpCard> createState() => _HandoverOtpCardState();
}

class _HandoverOtpCardState extends State<HandoverOtpCard> {
  String? _code;
  int _remainingSeconds = 0;
  bool _loading = true;
  bool _retrying = false;
  String? _error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant HandoverOtpCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fetchPath != widget.fetchPath) {
      _load();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startTimer(int seconds) {
    _timer?.cancel();
    _remainingSeconds = seconds > 0 ? seconds : 0;
    if (_remainingSeconds <= 0) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_remainingSeconds <= 1) {
        t.cancel();
        setState(() => _remainingSeconds = 0);
      } else {
        setState(() => _remainingSeconds--);
      }
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await apiClient.get(widget.fetchPath);
      final data =
          (res.data as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      final code = data[widget.codeField]?.toString() ?? '';
      final expires = (data['expires_in_seconds'] as num?)?.toInt() ?? 0;
      if (!mounted) return;
      setState(() {
        _code = code.length == 6 ? code : null;
        _loading = false;
      });
      _startTimer(expires);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Code temporarily unavailable. Tap Retry to refresh.';
      });
    }
  }

  Future<void> _renewOrRetry() async {
    setState(() {
      _retrying = true;
      _error = null;
    });
    try {
      final path = _remainingSeconds <= 0
          ? widget.regeneratePath
          : widget.renewPath;
      final res = await apiClient.post(path);
      final data =
          (res.data as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      final code = data[widget.codeField]?.toString() ?? '';
      final expires = (data['expires_in_seconds'] as num?)?.toInt() ?? 0;
      if (!mounted) return;
      setState(() {
        _code = code.length == 6 ? code : _code;
        _retrying = false;
      });
      _startTimer(expires);
    } catch (_) {
      // Fallback to GET if renew/regenerate hit cooldown
      if (mounted) {
        setState(() => _retrying = false);
        await _load();
      }
    }
  }

  String _formatCountdown(int secs) {
    final m = (secs ~/ 60).toString().padLeft(2, '0');
    final s = (secs % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final expired = _remainingSeconds <= 0;
    return Semantics(
      identifier: widget.semanticsId,
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: OdSaathiColors.signatureTeal,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Text(
              widget.title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: SizedBox(
                  height: 24,
                  width: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                  ),
                ),
              )
            else if (_code != null)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: _code!
                    .split('')
                    .map(
                      (d) => Container(
                        width: 36,
                        height: 44,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          d,
                          style: const TextStyle(
                            color: OdSaathiColors.signatureTeal,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              )
            else
              Text(
                _error ?? 'Waiting for verification code…',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            const SizedBox(height: 10),
            Text(
              widget.subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  expired ? Icons.timer_off_outlined : Icons.timer_outlined,
                  size: 15,
                  color: expired ? Colors.amberAccent : Colors.white70,
                ),
                const SizedBox(width: 5),
                Text(
                  expired
                      ? 'Code expired'
                      : 'Expires in ${_formatCountdown(_remainingSeconds)}',
                  style: TextStyle(
                    color: expired ? Colors.amberAccent : Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 12),
                TextButton.icon(
                  onPressed: _retrying ? null : _renewOrRetry,
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.white.withValues(alpha: 0.16),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    minimumSize: const Size(0, 32),
                  ),
                  icon: Icon(
                    Icons.refresh_rounded,
                    size: 15,
                    color: Colors.white,
                  ),
                  label: Text(
                    _retrying
                        ? 'Updating…'
                        : expired
                        ? 'Retry code'
                        : 'Renew',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
