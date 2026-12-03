part of 'cards_page.dart';

enum _PhotoKind { avatar, card, profile }

extension _PhotoEditor on _CardEditorState {
  Future<void> _cropPhoto(_PhotoKind kind) async {
    final bytes = switch (kind) {
      _PhotoKind.avatar => _design.portrait,
      _PhotoKind.card => _design.cover,
      _PhotoKind.profile => _design.profileCover,
    };
    if (bytes == null) return;
    final ratio = switch (kind) {
      _PhotoKind.avatar => 1.0,
      _PhotoKind.card => _design.layout == CardLayout.portrait ? 1.1 : 1.7,
      _PhotoKind.profile => 2.4,
    };
    final cropped = await Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(
        builder: (_) => _CropPhoto(bytes: bytes, aspect: ratio),
      ),
    );
    if (!mounted || cropped == null) return;
    _change(() {
      switch (kind) {
        case _PhotoKind.avatar:
          _design.portrait = cropped;
        case _PhotoKind.card:
          _design.cover = cropped;
        case _PhotoKind.profile:
          _design.profileCover = cropped;
          _design.profileFocal = 0;
      }
    });
  }
}

class _CropPhoto extends StatefulWidget {
  const _CropPhoto({required this.bytes, required this.aspect});
  final Uint8List bytes;
  final double aspect;

  @override
  State<_CropPhoto> createState() => _CropPhotoState();
}

class _CropPhotoState extends State<_CropPhoto> {
  double _x = 0, _y = 0, _zoom = 1;
  bool _busy = false;

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final bytes = await cropCardImage(
        widget.bytes,
        widget.aspect,
        _x,
        _y,
        _zoom,
      );
      if (mounted) Navigator.of(context).pop(bytes);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text(UiCopy.chuaCatDuocAnh)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final alignment = Alignment(_x, _y);
    return Scaffold(
      appBar: AppBar(title: const Text(UiCopy.catAnh)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 395),
              child: AspectRatio(
                aspectRatio: widget.aspect,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(IcardTokens.medium),
                  child: Transform.scale(
                    scale: _zoom,
                    alignment: alignment,
                    child: Image.memory(
                      widget.bytes,
                      fit: BoxFit.cover,
                      alignment: alignment,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Text(UiCopy.thuPhongAnh),
          Slider(
            value: _zoom,
            min: 1,
            max: 2,
            onChanged: _busy ? null : (value) => setState(() => _zoom = value),
          ),
          const Text(UiCopy.viTriNgang),
          Slider(
            value: _x,
            min: -1,
            max: 1,
            onChanged: _busy ? null : (value) => setState(() => _x = value),
          ),
          const Text(UiCopy.viTriDoc),
          Slider(
            value: _y,
            min: -1,
            max: 1,
            onChanged: _busy ? null : (value) => setState(() => _y = value),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.all(15),
        child: FilledButton(
          onPressed: _busy ? null : _save,
          child: const Text(UiCopy.luuAnhDaCat),
        ),
      ),
    );
  }
}
