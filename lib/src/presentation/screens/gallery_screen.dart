import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:ui' as ui;

import '../../data/providers.dart';
import '../theme/theme.dart';
import '../widgets/common.dart';
import 'editor_screen.dart';

/// Gallery screen:
/// - Shows user's saved drawings
/// - Handles auth gating (guest vs signed-in)
/// - Supports create/edit/delete flows
class GalleryScreen extends ConsumerWidget {
  const GalleryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Provider-driven: async images list and auth state are independent streams.
    // This keeps UI declarative and avoids manual state syncing.
    final images = ref.watch(fetchImagesProvider);
    final authState = ref.watch(authStateProvider);

    return Scaffold(
      backgroundColor: Colors.black, // background behind rounded corners
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(
            bottom: Radius.circular(18),
          ),
          child: BackdropFilter(
            // Glass/blur effect over background images.
            filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: AppBar(
              backgroundColor: const Color(0x351C75).withOpacity(0.65),
              elevation: 0,
              centerTitle: true,

              title: const Text(
                'Галерея',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),

              leading: IconButton(
                tooltip: 'Выйти',
                icon: const Icon(Icons.logout, color: Color(0xFFFF5A5F)),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Выйти из аккаунта?'),
                      content: const Text('Вы точно хотите выйти?'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Отмена'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text(
                            'Выйти',
                            style: TextStyle(color: Color(0xFFFF5A5F)),
                          ),
                        ),
                      ],
                    ),
                  );

                  if (ok == true) {
                    await ref.read(authServiceProvider).signOut();
                  }
                },
              ),


              actions: [
                IconButton(
                  // Create new drawing.
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const EditorScreen()),
                  ),
                  icon: const Icon(Icons.add_outlined, color: Colors.white),
                ),
              ],
            ),
          ),
        ),
      ),

      body: Stack(
        fit: StackFit.expand,
        children: [
          // Background layers are outside the scrollable content.
          // They do not rebuild with grid items and keep the UI consistent.
          Image.asset(
            'assets/images/bg_gradient.jpg', // <-- укажи свой путь
            fit: BoxFit.fill,
          ),

          Image.asset(
            'assets/images/bg_pattern.jpg', // <-- укажи свой путь
            fit: BoxFit.fill,
          ),

          // Foreground content: depends on auth, then on images.
          authState.when(
            data: (user) {
              // Auth gate: prevents showing/refreshing private images when not signed in.
              if (user == null) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.lock_outline,
                        size: 48,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Требуется авторизация',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                );
              }

              return images.when(
                data: (list) {
                  // Empty state with a clear CTA.
                  if (list.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.image_not_supported_outlined,
                            size: 48,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Нет сохраненных рисунков',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  // Pull-to-refresh triggers provider re-fetch.
                  return RefreshIndicator(
                    onRefresh: () async =>
                        ref.refresh(fetchImagesProvider.future),
                    color: AppColors.primary,
                    backgroundColor: AppColors.surface,
                    child: GridView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: list.length,
                      gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        childAspectRatio: 3 / 4,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                      ),
                      itemBuilder: (context, i) {
                        final item = list[i];
                        debugPrint('item=${item.id} bytes=${item.pngBytes?.length}');

                        // Gesture policy:
                        // - tap => open editor in edit mode
                        // - long press => destructive action (delete confirm)
                        return GestureDetector(
                          onLongPress: () =>
                              _confirmDelete(context, ref, item.id),
                          onTap: () {
                            // ✅ Open editor to edit selected image.
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => EditorScreen(image: item),
                              ),
                            );
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.border,
                                width: 1.5,
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(11),
                              // Render cached bytes if available; fallback to placeholder.
                              child: item.pngBytes != null &&
                                  item.pngBytes!.isNotEmpty
                                  ? Image.memory(
                                item.pngBytes!,
                                fit: BoxFit.cover,
                                // Defensive UI: corrupted bytes shouldn't crash the list.
                                errorBuilder: (_, __, ___) {
                                  return Container(
                                    color: AppColors.surface,
                                    child: Center(
                                      child: Icon(
                                        Icons.error_outline,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  );
                                },
                              )
                                  : Container(
                                color: AppColors.surface,
                                child: Center(
                                  child: Icon(
                                    Icons.image_outlined,
                                    color: AppColors.textSecondary,
                                    size: 32,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
                loading: () => Center(
                  child: CircularProgressIndicator(
                    valueColor:
                    AlwaysStoppedAnimation<Color>(AppColors.primary),
                  ),
                ),
                // Keep error UI minimal; details can be logged elsewhere (Crashlytics/Sentry).
                error: (err, stack) => SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Ошибка: $err\n\n$stack',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ),

              );
            },
            loading: () => Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
              ),
            ),
            error: (err, stack) => Center(
              child: Text(
                'Ошибка: $err',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Confirm dialog for deleting an image.
  /// Delete is a provider-driven async side-effect; UI shows result via snack/toast helpers.
  void _confirmDelete(BuildContext context, WidgetRef ref, String imageId) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить рисунок?'),
        content: const Text('Действие необратимо.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await ref.read(deleteImageProvider(imageId).future);
                // Guard UI calls after async: widget may have been disposed.
                if (context.mounted) showSuccess(context, 'Удалено');
              } catch (e) {
                if (context.mounted) {
                  showError(context, 'Ошибка удаления: $e');
                }
              }
            },
            child: const Text(
              'Удалить',
              style: TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
  }
}
