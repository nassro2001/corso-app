import 'dart:typed_data';

import 'package:corso_core/corso_core.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../widgets/adaptive.dart';
import 'order_draft.dart';

/// Choisit au plus [max] photos ; liste vide si la personne renonce.
typedef PhotoPicker =
    Future<List<Uint8List>> Function(BuildContext context, int max);

enum _Source { camera, gallery }

/// Appareil photo ou galerie, puis l'outil du système (photos réduites à
/// 1600 px en JPEG : moins de 2 Mo, envoi rapide en 3G).
Future<List<Uint8List>> systemPhotoPicker(BuildContext context, int max) async {
  final source = await _chooseSource(context);
  if (source == null) return const [];
  final picker = ImagePicker();
  const side = 1600.0;
  const quality = 75;
  final files = source == _Source.camera
      ? [
          ?await picker.pickImage(
            source: ImageSource.camera,
            maxWidth: side,
            maxHeight: side,
            imageQuality: quality,
          ),
        ]
      : await picker.pickMultiImage(
          maxWidth: side,
          maxHeight: side,
          imageQuality: quality,
          limit: max > 1 ? max : null,
        );
  return [for (final f in files.take(max)) await f.readAsBytes()];
}

/// Feuille d'actions iOS sur iPhone, feuille Material sur Android.
Future<_Source?> _chooseSource(BuildContext context) {
  const camera = 'Prendre une photo';
  const gallery = 'Choisir dans la galerie';
  if (isIos(context)) {
    return showCupertinoModalPopup<_Source>(
      context: context,
      builder: (context) => CupertinoActionSheet(
        actions: [
          CupertinoActionSheetAction(
            onPressed: () => Navigator.of(context).pop(_Source.camera),
            child: const Text(camera),
          ),
          CupertinoActionSheetAction(
            onPressed: () => Navigator.of(context).pop(_Source.gallery),
            child: const Text(gallery),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
      ),
    );
  }
  return showModalBottomSheet<_Source>(
    context: context,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text(camera),
            onTap: () => Navigator.of(context).pop(_Source.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text(gallery),
            onTap: () => Navigator.of(context).pop(_Source.gallery),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

/// « Photos de la marchandise » dans Votre demande : jusqu'à 4, envoyées dès
/// l'ajout ; chacune se retire, et se renvoie si l'envoi a raté.
class GoodsPhotosField extends StatelessWidget {
  const GoodsPhotosField({
    super.key,
    required this.draft,
    required this.courses,
    this.picker = systemPhotoPicker,
  });

  final OrderDraft draft;
  final CourseService courses;
  final PhotoPicker picker;

  Future<void> _add(BuildContext context) async {
    final left = OrderDraft.maxPhotos - draft.photos.length;
    final picked = await picker(context, left);
    var refused = 0;
    for (final bytes in picked.take(left)) {
      final type = photoContentType(bytes);
      if (type == null) {
        refused++;
        continue;
      }
      final photo = GoodsPhoto(bytes, contentType: type);
      draft.addPhoto(photo);
      _upload(photo);
    }
    if (refused > 0 && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Ce format de photo n\'est pas pris en charge.'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: CorsoColors.navy,
          ),
        );
    }
  }

  Future<void> _upload(GoodsPhoto photo) async {
    photo.failed = false;
    draft.photoChanged();
    try {
      photo.id = await courses.uploadPhoto(
        photo.bytes,
        contentType: photo.contentType,
      );
    } on ApiException {
      photo.failed = true;
    }
    draft.photoChanged();
  }

  @override
  Widget build(BuildContext context) {
    final photos = draft.photos;
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 10.0;
        final side = (box.maxWidth - gap * 3) / 4;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (i, p) in photos.indexed)
              _PhotoTile(
                key: Key('goods-photo-$i'),
                photo: p,
                side: side,
                index: i + 1,
                onRemove: () => draft.removePhoto(p),
                onRetry: () => _upload(p),
              ),
            if (photos.length < OrderDraft.maxPhotos)
              _AddTile(side: side, onTap: () => _add(context)),
          ],
        );
      },
    );
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.side, required this.onTap});

  final double side;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: side,
      height: side,
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: CorsoColors.fieldBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('add-goods-photo'),
          onTap: onTap,
          child: Semantics(
            button: true,
            label: 'Ajouter une photo de la marchandise',
            excludeSemantics: true,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.add_a_photo_outlined,
                  color: CorsoColors.orangeDark,
                  size: 26,
                ),
                const SizedBox(height: 4),
                FittedBox(
                  child: Text(
                    'Ajouter',
                    style: CorsoFonts.manrope(
                      size: 14,
                      weight: FontWeight.w700,
                      color: CorsoColors.orangeDark,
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
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({
    super.key,
    required this.photo,
    required this.side,
    required this.index,
    required this.onRemove,
    required this.onRetry,
  });

  final GoodsPhoto photo;
  final double side;
  final int index;
  final VoidCallback onRemove;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: side,
      height: side,
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Semantics(
                image: true,
                label:
                    'Photo $index de la marchandise'
                    '${photo.uploading ? ', envoi en cours' : ''}',
                child: Image.memory(
                  photo.bytes,
                  fit: BoxFit.cover,
                  cacheWidth: 300,
                  gaplessPlayback: true,
                ),
              ),
            ),
          ),
          if (photo.uploading)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          if (photo.failed)
            Positioned.fill(
              child: Material(
                color: CorsoColors.error.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onRetry,
                  child: Semantics(
                    button: true,
                    label: 'Envoi raté : renvoyer la photo $index',
                    excludeSemantics: true,
                    child: const Center(
                      child: Icon(
                        Icons.refresh_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          // Zone de 44 × 44 pt dans le coin, pastille visible de 26 pt.
          Positioned(
            top: 0,
            right: 0,
            child: Semantics(
              button: true,
              label: 'Retirer la photo $index',
              excludeSemantics: true,
              child: GestureDetector(
                key: Key('remove-goods-photo-$index'),
                behavior: HitTestBehavior.opaque,
                onTap: onRemove,
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: const BoxDecoration(
                        color: CorsoColors.navy,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.close_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Photos de la marchandise en lecture (suivi) : vignettes ; un appui
/// ouvre la photo en grand.
class GoodsPhotoStrip extends StatelessWidget {
  const GoodsPhotoStrip({super.key, required this.photos});

  final List<Uint8List> photos;

  void _open(BuildContext context, int index) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (context) => _PhotoViewer(photos: photos, initial: index),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (i, bytes) in photos.indexed)
          Semantics(
            button: true,
            label: 'Voir la photo ${i + 1} de la marchandise',
            excludeSemantics: true,
            child: GestureDetector(
              key: Key('trip-photo-$i'),
              onTap: () => _open(context, i),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(
                  bytes,
                  width: 64,
                  height: 64,
                  fit: BoxFit.cover,
                  cacheWidth: 200,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _PhotoViewer extends StatelessWidget {
  const _PhotoViewer({required this.photos, required this.initial});

  final List<Uint8List> photos;
  final int initial;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Votre marchandise'),
        leading: IconButton(
          tooltip: 'Fermer',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: PageView(
        controller: PageController(initialPage: initial),
        children: [
          for (final bytes in photos)
            InteractiveViewer(
              maxScale: 4,
              child: Center(child: Image.memory(bytes)),
            ),
        ],
      ),
    );
  }
}
