/// The small screens the photo flow shares: the key/offline gate, the
/// camera-or-gallery choice, the reading state and a problem card.
library;

import 'package:material_ui/material_ui.dart';

import '../../assistant/assistant.dart';
import '../shared/shared.dart';

/// Shown before a photo is read when [readiness] says it cannot be.
class PhotoGateView extends StatelessWidget {
  const PhotoGateView({
    super.key,
    required this.readiness,
    this.onAddKey,
    this.onTypeInstead,
    this.onTryAgain,
  });

  final PhotoReadiness readiness;
  final VoidCallback? onAddKey;
  final VoidCallback? onTypeInstead;
  final VoidCallback? onTryAgain;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool needsKey = readiness == PhotoReadiness.needsKey;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: AuroraEmptyState(
          inCard: true,
          icon: Icon(
            needsKey ? Icons.key_outlined : Icons.wifi_off_outlined,
            size: 26,
            color: c.mid,
          ),
          title: needsKey ? 'A key is needed' : "You're offline",
          message: needsKey ? 'Reading a photo needs an AI key.' : "Photo reading needs a connection. Try again when you're back online.",
          action: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (needsKey) ...<Widget>[
                AuroraPillButton(
                  label: 'Add a key',
                  expanded: true,
                  onPressed: onAddKey,
                ),
                const SizedBox(height: 10),
                AuroraPillButton(
                  label: 'Type it instead',
                  kind: AuroraPillButtonKind.soft,
                  expanded: true,
                  onPressed: onTypeInstead,
                ),
              ] else
                AuroraPillButton(
                  label: 'Try again',
                  expanded: true,
                  onPressed: onTryAgain,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Camera or gallery, before any photo is taken.
class PhotoPickView extends StatelessWidget {
  const PhotoPickView({
    super.key,
    required this.onCamera,
    required this.onGallery,
    this.title = 'Add a photo',
    this.subtitle,
  });

  final VoidCallback onCamera;
  final VoidCallback onGallery;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: AuroraEmptyState(
          inCard: true,
          icon: Icon(Icons.photo_camera_outlined, size: 26, color: c.mid),
          title: title,
          message:
              subtitle ??
              'Take a picture or choose one from your gallery. '
                  'Aurora reads it and you check everything before it is added.',
          action: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              AuroraPillButton(
                label: 'Take a photo',
                expanded: true,
                onPressed: onCamera,
              ),
              const SizedBox(height: 10),
              AuroraPillButton(
                label: 'Choose from gallery',
                kind: AuroraPillButtonKind.soft,
                expanded: true,
                onPressed: onGallery,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The photo with the scan line while it is being read. [onCancel] stops the
/// reading; [child] is the picture itself.
class PhotoReadingView extends StatelessWidget {
  const PhotoReadingView({
    super.key,
    required this.child,
    required this.title,
    this.subtitle = 'You can fix anything I get wrong',
    this.onCancel,
  });

  final Widget child;
  final String title;
  final String subtitle;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Column(
      children: <Widget>[
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              ColoredBox(color: c.plate, child: child),
              const Positioned.fill(child: PhotoScanLine()),
              if (onCancel != null)
                Positioned(
                  top: 12,
                  left: 12,
                  child: AuroraIconButton(
                    icon: Icon(Icons.close, size: 20, color: c.black),
                    semanticLabel: 'Close',
                    onPressed: onCancel,
                    backgroundColor: c.white,
                    foregroundColor: c.black,
                    iconSize: 20,
                    visualSize: 44,
                  ),
                ),
            ],
          ),
        ),
        Container(
          width: double.infinity,
          color: c.black,
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(title, style: theme.text.title21.copyWith(color: c.white)),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: theme.text.body15.copyWith(color: c.onmute),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A line that slides down the photo while it is read. Static when the system
/// asks for reduced motion.
class PhotoScanLine extends StatefulWidget {
  const PhotoScanLine({super.key});

  @override
  State<PhotoScanLine> createState() => _PhotoScanLineState();
}

class _PhotoScanLineState extends State<PhotoScanLine>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The motion setting comes from the media query, which initState cannot
    // read yet, so the sweep starts here, once.
    if (_started) return;
    _started = true;
    if (!AuroraMotion.reduced(context)) {
      _controller.repeat(reverse: true);
    }
  }

  bool _started = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return AnimatedBuilder(
          animation: _controller,
          builder: (BuildContext context, Widget? child) {
            final double t = AuroraMotion.reduced(context)
                ? 0.4
                : _controller.value;
            final double top = (constraints.maxHeight - 4) * t;
            return Stack(
              children: <Widget>[
                Positioned(
                  left: 20,
                  right: 20,
                  top: top,
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.colors.white,
                      borderRadius: BorderRadius.circular(2),
                      boxShadow: const <BoxShadow>[
                        BoxShadow(
                          color: Color.fromRGBO(255, 255, 255, 0.7),
                          blurRadius: 18,
                          spreadRadius: 4,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

/// Something went wrong reading the photo: the message plus one way on.
class PhotoProblemView extends StatelessWidget {
  const PhotoProblemView({
    super.key,
    required this.problem,
    this.onRetry,
    this.onOpenKeys,
    this.onOpenTalk,
  });

  final PhotoProblem problem;
  final VoidCallback? onRetry;
  final VoidCallback? onOpenKeys;
  final VoidCallback? onOpenTalk;

  @override
  Widget build(BuildContext context) {
    // Without a specific place to go, the one way on is to try another photo.
    final VoidCallback? action = switch (problem.action) {
      TextAction.openCamera || null => onRetry,
      TextAction.openKeys => onOpenKeys,
      TextAction.openMemory => onOpenTalk,
    };
    final String actionLabel = switch (problem.action) {
      TextAction.openKeys => 'Add a key',
      TextAction.openMemory => 'Open Talk',
      TextAction.openCamera || null => 'Try again',
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: AuroraEmptyState(
          inCard: true,
          icon: Icon(Icons.broken_image_outlined, size: 26),
          title: 'Could not read that photo',
          message: problem.message,
          action: action == null
              ? null
              : AuroraPillButton(
                  label: actionLabel,
                  expanded: true,
                  onPressed: action,
                ),
        ),
      ),
    );
  }
}
