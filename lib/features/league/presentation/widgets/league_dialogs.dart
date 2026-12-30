import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/core/widgets/photo_editor.dart';
import 'package:rivalfit/features/league/presentation/widgets/league_emblem_icon.dart';
import 'package:rivalfit/core/widgets/sheet_keyboard_inset.dart';
import 'package:share_plus/share_plus.dart';

Future<bool?> showCreateLeagueSheet(
  BuildContext context, {
  String initialEmoji = '🏆',
  required Future<String?> Function(
    String name,
    String emoji,
    String? socialBet,
    Uint8List? photoBytes,
    String? photoFileName,
  )
  onCreate,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: false,
    enableDrag: false,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) =>
        CreateLeagueSheet(initialEmoji: initialEmoji, onCreate: onCreate),
  );
}

Future<String?> showLeagueCodeSheet(
  BuildContext context, {
  String initialCode = '',
  String? initialError,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) =>
        _LeagueCodeSheet(initialCode: initialCode, initialError: initialError),
  );
}

const _downloadLink = 'https://rivalfit.iscx.site/#descargar';

Future<void> showShareRivalFitSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _ShareRivalFitSheet(),
  );
}

class _ShareRivalFitSheet extends StatefulWidget {
  const _ShareRivalFitSheet();

  @override
  State<_ShareRivalFitSheet> createState() => _ShareRivalFitSheetState();
}

class _ShareRivalFitSheetState extends State<_ShareRivalFitSheet> {
  String? _feedback;
  bool _failed = false;
  bool _sharing = false;

  Future<void> _share() async {
    if (_sharing) return;
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null || !box.hasSize
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    setState(() {
      _sharing = true;
      _feedback = null;
    });
    try {
      await SharePlus.instance.share(
        ShareParams(
          text:
              'Descarga RivalFit para entrenar y competir con tus amigos.'
              '\n\n$_downloadLink',
          sharePositionOrigin: origin,
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _feedback = 'No pudimos abrir las opciones para compartir.';
          _failed = true;
        });
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _copy() async {
    if (_sharing) return;
    try {
      await Clipboard.setData(const ClipboardData(text: _downloadLink));
      if (!mounted) return;
      setState(() {
        _feedback = 'Enlace copiado';
        _failed = false;
      });
    } on PlatformException {
      if (!mounted) return;
      setState(() {
        _feedback = 'No se pudo copiar el enlace. Inténtalo de nuevo.';
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) => _LeagueSheet(
    title: 'Compartir RivalFit',
    content: [
      const Text(
        'Envía el enlace de descarga a tus amigos.',
        style: TextStyle(color: AppColors.grayMain),
      ),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.carbon,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'RivalFit',
              style: TextStyle(
                color: AppColors.volt,
                fontSize: 27,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
                letterSpacing: -1.2,
              ),
            ),
            SizedBox(height: 6),
            SelectableText(
              _downloadLink,
              style: TextStyle(color: Colors.white70),
            ),
          ],
        ),
      ),
      if (_feedback case final message?)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Semantics(
            liveRegion: true,
            child: Text(
              message,
              style: TextStyle(
                color: _failed ? AppColors.danger : AppColors.grayMain,
              ),
            ),
          ),
        ),
    ],
    actions: [
      FilledButton.icon(
        onPressed: _sharing ? null : _share,
        icon: const Icon(Icons.share_outlined, size: 18),
        label: const Text('Compartir enlace'),
        style: _voltButton,
      ),
      const SizedBox(height: 6),
      FilledButton.tonalIcon(
        onPressed: _sharing ? null : _copy,
        icon: const Icon(Icons.content_copy_rounded, size: 18),
        label: const Text('Copiar enlace'),
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.panelSoft,
          foregroundColor: AppColors.carbon,
          minimumSize: const Size(0, 48),
        ),
      ),
    ],
  );
}

final _voltButton = FilledButton.styleFrom(
  backgroundColor: AppColors.volt,
  foregroundColor: AppColors.carbon,
  disabledBackgroundColor: AppColors.panelSoft,
  disabledForegroundColor: AppColors.grayMain,
  minimumSize: const Size(0, 48),
);

InputDecoration _leagueField(String hint) => InputDecoration(
  hintText: hint,
  hintStyle: const TextStyle(color: AppColors.grayMain),
  filled: true,
  fillColor: AppColors.panelSoft,
  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide.none,
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: AppColors.volt, width: 2),
  ),
);

class _LeagueSheet extends StatelessWidget {
  const _LeagueSheet({
    required this.title,
    required this.content,
    required this.actions,
    this.busy = false,
  });

  final String title;
  final List<Widget> content;
  final List<Widget> actions;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !busy,
      child: SheetKeyboardInset(
        child: Material(
          color: AppColors.iceBackground,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            maintainBottomViewPadding: true,
            minimum: const EdgeInsets.fromLTRB(20, 10, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                style: const TextStyle(
                                  color: AppColors.carbon,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: busy
                                  ? null
                                  : () => Navigator.of(context).pop(),
                              tooltip: 'Cerrar',
                              icon: const Icon(
                                Icons.close_rounded,
                                color: AppColors.carbon,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ...content,
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                ...actions,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CreateLeagueSheet extends StatefulWidget {
  final String initialEmoji;
  final Future<String?> Function(
    String name,
    String emoji,
    String? socialBet,
    Uint8List? photoBytes,
    String? photoFileName,
  )
  onCreate;

  const CreateLeagueSheet({
    super.key,
    this.initialEmoji = '🏆',
    required this.onCreate,
  });

  @override
  State<CreateLeagueSheet> createState() => _CreateLeagueSheetState();
}

class _CreateLeagueSheetState extends State<CreateLeagueSheet> {
  late final TextEditingController _controller;
  late final TextEditingController _betController;
  Uint8List? _photoBytes;
  String? _photoFileName;
  bool _creating = false;
  bool _pickingPhoto = false;
  bool _showChallenge = false;
  String? _nameError;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    _betController = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    _betController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    if (_pickingPhoto || _creating) return;
    FocusScope.of(context).unfocus();
    setState(() => _pickingPhoto = true);
    try {
      // Da al botón la oportunidad de pintar su estado antes de abrir Android.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final file = await pickPhotoFromGallery();
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _photoBytes = bytes;
        _photoFileName = file.name;
        _error = null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'No pudimos abrir la foto.');
    } finally {
      if (mounted) setState(() => _pickingPhoto = false);
    }
  }

  Future<void> _submit() async {
    final name = _controller.text.trim();
    final socialBet = _betController.text.trim();
    if (_creating || _pickingPhoto) return;
    if (name.length < 3) {
      setState(() => _nameError = 'Escribe al menos 3 caracteres');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _creating = true;
      _error = null;
    });
    final error = await widget.onCreate(
      name,
      widget.initialEmoji,
      socialBet.isEmpty ? null : socialBet,
      _photoBytes,
      _photoFileName,
    );
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _creating = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    return _LeagueSheet(
      title: 'Crear liga',
      busy: _creating,
      content: [
        const Text(
          'Nombre de la liga',
          style: TextStyle(
            color: AppColors.carbon,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _controller,
          enabled: !_creating,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
          onChanged: (_) {
            if (_nameError != null) setState(() => _nameError = null);
          },
          style: const TextStyle(color: AppColors.carbon),
          decoration: _leagueField('Los del lunes')
              .copyWith(errorText: _nameError),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: _creating || _pickingPhoto ? null : _pickPhoto,
                borderRadius: BorderRadius.circular(14),
                child: Row(
                  children: [
                    LeagueBadge(
                      bytes: _photoBytes,
                      size: 54,
                      background: AppColors.carbon,
                    ),
                    const SizedBox(width: 10),
                    if (_pickingPhoto)
                      const SizedBox.square(
                        dimension: 17,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      const Icon(
                        Icons.edit_outlined,
                        size: 17,
                        color: AppColors.carbon,
                      ),
                    const SizedBox(width: 6),
                    const Flexible(
                      child: Text(
                        'Cambiar foto',
                        style: TextStyle(
                          color: AppColors.carbon,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_photoBytes != null)
              IconButton(
                tooltip: 'Quitar foto',
                onPressed: _creating
                    ? null
                    : () => setState(() {
                        _photoBytes = null;
                        _photoFileName = null;
                      }),
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.grayMain,
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton.tonalIcon(
          onPressed: _creating
              ? null
              : () => setState(() => _showChallenge = !_showChallenge),
          icon: Icon(_showChallenge ? Icons.expand_less : Icons.add_rounded),
          label: Text(
            _showChallenge
                ? 'Ocultar reto'
                : _betController.text.trim().isEmpty
                ? 'Añadir reto opcional'
                : 'Editar reto opcional',
          ),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.panelSoft,
            foregroundColor: AppColors.carbon,
            alignment: Alignment.centerLeft,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        if (_showChallenge) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _betController,
            enabled: !_creating,
            maxLength: 80,
            style: const TextStyle(color: AppColors.carbon),
            textCapitalization: TextCapitalization.sentences,
            decoration: _leagueField('Ej. El último paga la cena'),
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final suggestion in const [
                'El último paga la cena',
                'Quien pierda organiza la revancha',
              ])
                ActionChip(
                  label: Text(suggestion),
                  onPressed: _creating
                      ? null
                      : () => _betController.text = suggestion,
                ),
            ],
          ),
        ],
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              style: const TextStyle(color: AppColors.danger),
            ),
          ),
      ],
      actions: [
        FilledButton(
          onPressed: _creating || _pickingPhoto ? null : _submit,
          style: _voltButton,
          child: Text(_creating ? 'Creando…' : 'Crear liga'),
        ),
      ],
    );
  }
}

class _LeagueCodeSheet extends StatefulWidget {
  const _LeagueCodeSheet({
    required this.initialCode,
    required this.initialError,
  });

  final String initialCode;
  final String? initialError;

  @override
  State<_LeagueCodeSheet> createState() => _LeagueCodeSheetState();
}

class _LeagueCodeSheetState extends State<_LeagueCodeSheet> {
  late final _controller = TextEditingController.fromValue(
    TextEditingValue(
      text: widget.initialCode,
      selection: TextSelection(
        baseOffset: 0,
        extentOffset: widget.initialCode.length,
      ),
    ),
  );
  static final _validCode = RegExp(r'^[A-Z0-9]{6}$');
  late String? _error = widget.initialError;

  String get _code => _controller.text.toUpperCase();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_validCode.hasMatch(_code)) {
      setState(() => _error = 'Escribe las 6 letras o números del código.');
      return;
    }
    Navigator.of(context).pop(_code);
  }

  Future<void> _paste() async {
    final ClipboardData? clipboard;
    try {
      clipboard = await Clipboard.getData(Clipboard.kTextPlain);
    } on PlatformException {
      if (mounted) setState(() => _error = 'No se pudo leer el portapapeles.');
      return;
    }
    if (!mounted) return;
    final code = clipboard?.text?.trim().toUpperCase() ?? '';
    if (!_validCode.hasMatch(code)) {
      setState(() => _error = 'Copia un código de 6 letras o números.');
      return;
    }
    _controller.value = TextEditingValue(
      text: code,
      selection: TextSelection.collapsed(offset: code.length),
    );
    _clearError();
  }

  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }

  @override
  Widget build(BuildContext context) {
    return _LeagueSheet(
      title: 'Tengo un código',
      content: [
        TextField(
          controller: _controller,
          autofocus: true,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.go,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
            LengthLimitingTextInputFormatter(6),
          ],
          onChanged: (_) => _clearError(),
          onSubmitted: (_) => _submit(),
          style: const TextStyle(
            color: AppColors.carbon,
            fontSize: 19,
            letterSpacing: 3,
          ),
          decoration: _leagueField('ABC123').copyWith(
            labelText: 'Código de invitación',
            floatingLabelBehavior: FloatingLabelBehavior.always,
            errorText: _error,
            errorMaxLines: 3,
            helperText: '6 letras o números',
            suffixIcon: Padding(
              padding: const EdgeInsetsDirectional.only(end: 4),
              child: TextButton(
                onPressed: _paste,
                style: TextButton.styleFrom(foregroundColor: AppColors.carbon),
                child: const Text('Pegar'),
              ),
            ),
          ),
        ),
      ],
      actions: [
        FilledButton(
          onPressed: _submit,
          style: _voltButton,
          child: const Text('Ver liga'),
        ),
      ],
    );
  }
}
