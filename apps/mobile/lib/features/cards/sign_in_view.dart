part of 'cards_page.dart';

const _authRedirect = 'icard://auth/callback';

enum _AccountAction { login, signup, reset }

class _SignIn extends StatefulWidget {
  const _SignIn({required this.client});
  final SupabaseClient client;
  @override
  State<_SignIn> createState() => _SignInState();
}

class _SignInState extends State<_SignIn> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  var _action = _AccountAction.login;
  var _busy = false;
  var _hidden = true;
  String? _notice;
  bool _error = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _select(_AccountAction action) => setState(() {
    _action = action;
    _notice = null;
    _error = false;
  });

  Future<void> _submit() async {
    if (_busy) return;
    final email = _email.text.trim();
    final validEmail = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email);
    final requiresPassword = _action != _AccountAction.reset;
    final validPassword = _action == _AccountAction.signup
        ? _password.text.length >= 8
        : _password.text.isNotEmpty;
    if (!validEmail || (requiresPassword && !validPassword)) {
      setState(() {
        _error = true;
        _notice = !validEmail
            ? UiCopy.nhapDiaChiEmailHopLe
            : _action == _AccountAction.signup
            ? UiCopy.matKhauCanItNhat8KyTu
            : UiCopy.nhapMatKhauCuaBan;
      });
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _notice = null;
      _error = false;
    });
    try {
      final auth = widget.client.auth;
      switch (_action) {
        case _AccountAction.login:
          await auth.signInWithPassword(email: email, password: _password.text);
        case _AccountAction.signup:
          final result = await auth.signUp(
            email: email,
            password: _password.text,
            emailRedirectTo: _authRedirect,
          );
          if (mounted && result.session == null) {
            setState(() => _notice = UiCopy.moEmailXacNhanDeKichHoatTai);
          }
        case _AccountAction.reset:
          await auth.resetPasswordForEmail(email, redirectTo: _authRedirect);
          if (mounted) {
            setState(() => _notice = UiCopy.neuTaiKhoanTonTaiEmailDatLai);
          }
      }
    } on AuthException catch (error) {
      if (mounted) {
        setState(() {
          _error = true;
          _notice = switch (error.code) {
            'email_not_confirmed' => UiCopy.hayXacNhanEmailTruocKhiDangNhap,
            'signup_disabled' => UiCopy.duAnChuaBatDangKyQuaEmail,
            'over_email_send_rate_limit' => UiCopy.daGuiNhieuEmailVuiLongThuLai,
            _ =>
              _action == _AccountAction.login
                  ? UiCopy.kiemTraEmailMatKhauVaKetNoi
                  : UiCopy.chuaGuiDuocYeuCauKiemTraKet,
          };
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = true;
          _notice = UiCopy.kiemTraKetNoiRoiThuLai;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _title => switch (_action) {
    _AccountAction.login => UiCopy.dangNhap,
    _AccountAction.signup => UiCopy.taoTaiKhoan,
    _AccountAction.reset => UiCopy.quenMatKhau,
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(17, 13, 17, 25),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(IcardTokens.large),
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: IcardTokens.masthead,
                  ),
                  child: CustomPaint(
                    painter: const IcardPass(),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              IcardMark(size: 35),
                              SizedBox(width: 9),
                              Text(
                                UiCopy.iCard,
                                style: TextStyle(
                                  fontSize: 21,
                                  color: IcardTokens.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          Align(
                            alignment: Alignment.center,
                            child: TweenAnimationBuilder<double>(
                              tween: Tween(begin: .19, end: -.07),
                              duration: MediaQuery.disableAnimationsOf(context)
                                  ? Duration.zero
                                  : const Duration(milliseconds: 700),
                              curve: Curves.easeOutCubic,
                              builder: (context, angle, child) =>
                                  Transform.rotate(angle: angle, child: child),
                              child: Container(
                                width: 215,
                                height: 113,
                                padding: const EdgeInsets.all(13),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [
                                      IcardTokens.indigo,
                                      IcardTokens.violet,
                                    ],
                                  ),
                                  boxShadow: depth.lifted,
                                  borderRadius: BorderRadius.circular(
                                    IcardTokens.medium,
                                  ),
                                  border: Border.all(
                                    color: IcardTokens.bright.withValues(
                                      alpha: .4,
                                    ),
                                  ),
                                ),
                                child: const Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    IcardMark(size: 29),
                                    Spacer(),
                                    Text(
                                      UiCopy.danhThiepDienTu,
                                      style: TextStyle(
                                        color: IcardTokens.white,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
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
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 15),
                decoration: BoxDecoration(
                  color: IcardTokens.surface,
                  boxShadow: depth.soft,
                  border: Border.all(color: IcardTokens.line),
                  borderRadius: BorderRadius.circular(IcardTokens.large),
                ),
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _title,
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 20),
                      TextField(
                        controller: _email,
                        enabled: !_busy,
                        autofillHints: const [AutofillHints.email],
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: UiCopy.email,
                          prefixIcon: Icon(Icons.mail_outline_rounded),
                        ),
                      ),
                      if (_action != _AccountAction.reset) ...[
                        const SizedBox(height: 13),
                        TextField(
                          controller: _password,
                          enabled: !_busy,
                          obscureText: _hidden,
                          autofillHints: [
                            _action == _AccountAction.signup
                                ? AutofillHints.newPassword
                                : AutofillHints.password,
                          ],
                          onSubmitted: (_) => _submit(),
                          decoration: InputDecoration(
                            labelText: UiCopy.matKhau,
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            suffixIcon: IconButton(
                              tooltip: _hidden
                                  ? UiCopy.hienMatKhau
                                  : UiCopy.anMatKhau,
                              onPressed: () =>
                                  setState(() => _hidden = !_hidden),
                              icon: Icon(
                                _hidden
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (_notice case final notice?)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              notice,
                              style: TextStyle(
                                color: _error
                                    ? Theme.of(context).colorScheme.error
                                    : IcardTokens.forest,
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 14),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: _busy
                            ? const SizedBox.square(
                                dimension: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                _action == _AccountAction.reset
                                    ? UiCopy.guiEmailDatLai
                                    : _title,
                              ),
                      ),
                      if (_action == _AccountAction.login)
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          children: [
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => _select(_AccountAction.reset),
                              child: const Text(UiCopy.quenMatKhau2),
                            ),
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => _select(_AccountAction.signup),
                              child: const Text(UiCopy.dangKy),
                            ),
                          ],
                        )
                      else
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => _select(_AccountAction.login),
                          child: const Text(UiCopy.veDangNhap),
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
  );
}

class _RecoveryPassword extends StatefulWidget {
  const _RecoveryPassword({required this.client, required this.onDone});
  final SupabaseClient client;
  final VoidCallback onDone;

  @override
  State<_RecoveryPassword> createState() => _RecoveryPasswordState();
}

class _RecoveryPasswordState extends State<_RecoveryPassword> {
  final _password = TextEditingController();
  bool _busy = false;
  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _update() async {
    if (_password.text.length < 8) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(UiCopy.matKhauCanItNhat8KyTu)),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.client.auth.updateUser(
        UserAttributes(password: _password.text),
      );
      if (mounted) widget.onDone();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(UiCopy.chuaDoiDuocMatKhau)),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(UiCopy.datMatKhauMoi)),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        TextField(
          controller: _password,
          obscureText: true,
          autofillHints: const [AutofillHints.newPassword],
          decoration: const InputDecoration(labelText: UiCopy.matKhauMoi),
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: _busy ? null : _update,
          child: const Text(UiCopy.luuMatKhau),
        ),
      ],
    ),
  );
}
