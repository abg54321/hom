import 'package:flutter/material.dart';
import '../../app/theme/nexus_colors.dart';

class GlassDialog {
  static Future<bool?> confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
    required String cancelLabel,
    bool isDangerous = false,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: NexusColors.bgNavy,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(
            color: isDangerous ? NexusColors.rose : NexusColors.glassBorder,
          ),
        ),
        title: Text(title),
        content: Text(
          message,
          style: const TextStyle(color: NexusColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(cancelLabel),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor:
                  isDangerous ? NexusColors.rose : NexusColors.cyan,
              foregroundColor: NexusColors.bgDeep,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
  }
}
