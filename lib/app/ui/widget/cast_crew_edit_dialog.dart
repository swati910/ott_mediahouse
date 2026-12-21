import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../provider/themeProvider.dart';
import '../../provider/videoProvider.dart';

/// Edit Cast & Crew dialog: edits one stored cast/crew record (name, role,
/// description, profile image) with `PUT /api/Cast/Update`; a new image is
/// uploaded first with `POST /api/documents/upload`.
///
/// Returns the saved values (`castId`, `name`, `role`, `description`,
/// `image`) after a successful update, or null when cancelled/failed.
/// Used by the content details page and the Edit Content page.
Future<Map<String, String>?> showCastCrewEditDialog(
  BuildContext pageContext, {
  required Map<String, dynamic> item,
  required VideoProvider provider,
  required int fallbackContentId,
}) {
  final selectedThemeData =
      Provider.of<ThemeProvider>(pageContext, listen: false).getTheme;

  final int castId = int.tryParse(
          item['castId']?.toString() ?? item['id']?.toString() ?? '0') ??
      0;
  final int contentId =
      int.tryParse(item['contentId']?.toString() ?? '0') ?? fallbackContentId;
  final String initialName =
      (item['name'] ?? item['castName'] ?? '').toString();
  final String initialRole =
      (item['role'] ?? item['castRole'] ?? '').toString();
  final String initialDesc = (item['description'] ?? '').toString();
  final String initialImage =
      (item['image'] ?? item['imageUrl'] ?? item['castImage'] ?? '').toString();
  final int seasonId = int.tryParse(item['seasonId']?.toString() ?? '0') ?? 0;
  final int shortId = int.tryParse(item['shortId']?.toString() ?? '0') ?? 0;

  final nameController = TextEditingController(text: initialName);
  final roleController = TextEditingController(text: initialRole);
  final descriptionController = TextEditingController(text: initialDesc);

  // Image state: [selectedImageFile] is the newly picked file (previewed
  // from its bytes); [uploadedImageUrl] is its URL once uploaded. The
  // stored image ([initialImage]) is kept unless a new one uploads.
  PlatformFile? selectedImageFile;
  String? uploadedImageUrl;
  String? imageError;
  String? formError;
  bool isUploadingImage = false;
  bool isSaving = false;
  // Legacy names from the content's cast list have no cast record.
  final bool hasRecord = castId > 0;
  // A role/designation is required for crew; cast members may have none.
  final bool isCrew = item['isCrew'] == true || '${item['isCrew']}' == 'true';

  return showDialog<Map<String, String>>(
    context: pageContext,
    barrierDismissible: !isSaving,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (context, setDialogState) {
          Future<void> uploadSelected() async {
            final file = selectedImageFile;
            if (file == null) return;
            setDialogState(() {
              isUploadingImage = true;
              imageError = null;
            });
            final result = await provider.uploadCastImage(file);
            if (!dialogContext.mounted) return;
            setDialogState(() {
              isUploadingImage = false;
              // Ignore a result for a file that was replaced meanwhile.
              if (!identical(file, selectedImageFile)) return;
              if (result.isSuccess) {
                uploadedImageUrl = result.url;
              } else {
                uploadedImageUrl = null;
                imageError = result.error;
              }
            });
          }

          Future<void> pickImage() async {
            FilePickerResult? result;
            try {
              result = await FilePicker.platform.pickFiles(
                type: FileType.custom,
                allowedExtensions: VideoProvider.castImageExtensions,
                withData: true,
              );
            } catch (e) {
              setDialogState(() => imageError = 'Could not open the image '
                  'picker. Please try again.');
              return;
            }
            // Selection cancelled: keep everything as it was.
            if (result == null || result.files.isEmpty) return;
            final file = result.files.single;
            final invalid = VideoProvider.validateCastImage(file);
            if (invalid != null) {
              setDialogState(() => imageError = invalid);
              return;
            }
            setDialogState(() {
              selectedImageFile = file;
              uploadedImageUrl = null;
              formError = null;
            });
            await uploadSelected();
          }

          void discardSelectedImage() {
            setDialogState(() {
              selectedImageFile = null;
              uploadedImageUrl = null;
              imageError = null;
            });
          }

          Future<void> onUpdatePressed() async {
            if (isSaving || isUploadingImage) return;
            if (!hasRecord) {
              setDialogState(() => formError =
                  'This name comes from the content\'s old cast list and '
                      'has no cast record to update. Please add it with Add '
                      'Cast & Crew instead.');
              return;
            }
            final name = nameController.text.trim();
            final role = roleController.text.trim();
            if (name.isEmpty || (isCrew && role.isEmpty)) {
              setDialogState(() => formError = isCrew
                  ? 'Please enter name and role.'
                  : 'Please enter the name.');
              return;
            }

            setDialogState(() {
              isSaving = true;
              formError = null;
            });

            // A new image must be uploaded before saving; never save the
            // old image while reporting success.
            if (selectedImageFile != null && uploadedImageUrl == null) {
              await uploadSelected();
              if (!dialogContext.mounted) return;
              if (uploadedImageUrl == null) {
                setDialogState(() {
                  isSaving = false;
                  formError = 'The new image was not uploaded, so nothing '
                          'was saved. ${imageError ?? ''}'
                      .trim();
                });
                return;
              }
            }
            final imageToSave = uploadedImageUrl ?? initialImage;

            final success = await provider.updateCastMember(
              dialogContext,
              castId: castId,
              contentId: contentId > 0 ? contentId : fallbackContentId,
              name: name,
              role: role,
              description: descriptionController.text.trim(),
              image: imageToSave,
              seasonId: seasonId,
              shortId: shortId,
            );

            if (success) {
              // The server may reuse a URL for a replaced file: drop the
              // cached copies so the new picture is shown.
              for (final url in {initialImage.trim(), imageToSave.trim()}) {
                if (url.isNotEmpty) await NetworkImage(url).evict();
              }
              if (dialogContext.mounted) {
                Navigator.of(dialogContext).pop(<String, String>{
                  'castId': '$castId',
                  'name': name,
                  'role': role,
                  'description': descriptionController.text.trim(),
                  'image': imageToSave,
                });
              }
            } else if (dialogContext.mounted) {
              setDialogState(() {
                isSaving = false;
                formError = provider.lastCastUpdateError ??
                    'Failed to update cast details.';
              });
            }
          }

          final previewBytes = selectedImageFile?.bytes;
          final ImageProvider? previewImage = previewBytes != null
              ? MemoryImage(previewBytes)
              : (initialImage.trim().isNotEmpty
                  ? NetworkImage(initialImage.trim())
                  : null);
          final errorColor = Theme.of(context).colorScheme.error;

          return Dialog(
            backgroundColor: selectedThemeData.cardColor,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Container(
              width: 420,
              padding: const EdgeInsets.all(20),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Edit Cast & Crew',
                          style: TextStyle(
                            color: selectedThemeData.primaryColor,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.close,
                              color: selectedThemeData.canvasColor),
                          onPressed: isSaving
                              ? null
                              : () => Navigator.of(dialogContext).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Center(
                      child: Stack(
                        children: [
                          CircleAvatar(
                            key: const Key('castEditAvatar'),
                            radius: 40,
                            backgroundColor: selectedThemeData.primaryColor
                                .withOpacity(0.15),
                            backgroundImage: previewImage,
                            child: isUploadingImage
                                ? const CircularProgressIndicator(
                                    strokeWidth: 2)
                                : (previewImage == null
                                    ? Icon(Icons.person,
                                        size: 40,
                                        color: selectedThemeData.primaryColor)
                                    : null),
                          ),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: InkWell(
                              key: const Key('castEditPickImage'),
                              onTap: (isSaving || isUploadingImage)
                                  ? null
                                  : pickImage,
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: selectedThemeData.primaryColor,
                                  shape: BoxShape.circle,
                                  border:
                                      Border.all(color: Colors.white, width: 2),
                                ),
                                child: const Icon(Icons.camera_alt,
                                    size: 14, color: Colors.white),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: Text(
                        isUploadingImage
                            ? 'Uploading image…'
                            : selectedImageFile != null &&
                                    uploadedImageUrl != null
                                ? 'New image uploaded. Click Update to save.'
                                : 'JPG, PNG or WEBP',
                        key: const Key('castEditImageStatus'),
                        style: TextStyle(
                          fontSize: 12,
                          color: selectedThemeData.canvasColor.withOpacity(0.7),
                        ),
                      ),
                    ),
                    if (imageError != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        imageError!,
                        key: const Key('castEditImageError'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: errorColor, fontSize: 12),
                      ),
                      if (selectedImageFile != null && !isUploadingImage)
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 8,
                          children: [
                            TextButton(
                              key: const Key('castEditRetryUpload'),
                              onPressed: isSaving ? null : uploadSelected,
                              child: const Text('Retry upload'),
                            ),
                            TextButton(
                              key: const Key('castEditDiscardImage'),
                              onPressed: isSaving ? null : discardSelectedImage,
                              child: const Text('Keep current image'),
                            ),
                          ],
                        ),
                    ],
                    const SizedBox(height: 20),
                    TextField(
                      controller: nameController,
                      enabled: !isSaving,
                      style: TextStyle(color: selectedThemeData.canvasColor),
                      decoration: InputDecoration(
                        labelText: 'Name *',
                        labelStyle: TextStyle(
                            color:
                                selectedThemeData.canvasColor.withOpacity(0.7)),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: roleController,
                      enabled: !isSaving,
                      style: TextStyle(color: selectedThemeData.canvasColor),
                      decoration: InputDecoration(
                        labelText: isCrew
                            ? 'Role / Designation *'
                            : 'Role / Designation',
                        labelStyle: TextStyle(
                            color:
                                selectedThemeData.canvasColor.withOpacity(0.7)),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: descriptionController,
                      enabled: !isSaving,
                      maxLines: 2,
                      style: TextStyle(color: selectedThemeData.canvasColor),
                      decoration: InputDecoration(
                        labelText: 'Description (Optional)',
                        labelStyle: TextStyle(
                            color:
                                selectedThemeData.canvasColor.withOpacity(0.7)),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    if (formError != null) ...[
                      const SizedBox(height: 14),
                      Text(
                        formError!,
                        key: const Key('castEditFormError'),
                        style: TextStyle(color: errorColor),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: isSaving
                              ? null
                              : () => Navigator.of(dialogContext).pop(),
                          child: Text('Cancel',
                              style: TextStyle(
                                  color: selectedThemeData.canvasColor)),
                        ),
                        const SizedBox(width: 12),
                        ElevatedButton(
                          key: const Key('castEditUpdate'),
                          onPressed: (isSaving || isUploadingImage)
                              ? null
                              : onUpdatePressed,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: selectedThemeData.primaryColor,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 20, vertical: 12),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8)),
                          ),
                          child: isSaving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white),
                                )
                              : const Text('Update'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}
