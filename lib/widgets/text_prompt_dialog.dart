import 'package:flutter/material.dart';

/// A one-field text dialog that returns the entered text, or null if
/// cancelled.
///
/// It owns its controller, so the controller is disposed only after the
/// dialog route is gone. Disposing a controller right after `showDialog`
/// returned crashed on a real phone ('_dependents.isEmpty') because the
/// closing animation still used it.
class TextPromptDialog extends StatefulWidget {
  const TextPromptDialog({
    super.key,
    this.title,
    this.initialText = '',
    this.hintText,
    this.prefixText,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.fontSize,
    this.backgroundColor,
    this.showCancel = true,
  });

  final String? title;
  final String initialText;
  final String? hintText;
  final String? prefixText;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final double? fontSize;
  final Color? backgroundColor;
  final bool showCancel;

  static Future<String?> show(BuildContext context, TextPromptDialog dialog) =>
      showDialog<String>(context: context, builder: (_) => dialog);

  @override
  State<TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<TextPromptDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialText);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: const RoundedRectangleBorder(),
      backgroundColor: widget.backgroundColor,
      title: widget.title == null ? null : Text(widget.title!),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: widget.keyboardType,
        textCapitalization: widget.textCapitalization,
        textInputAction: TextInputAction.done,
        style: widget.fontSize == null ? null : TextStyle(fontSize: widget.fontSize),
        decoration: InputDecoration(
          hintText: widget.hintText,
          prefixText: widget.prefixText,
        ),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        if (widget.showCancel)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('CANCEL'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(widget.showCancel ? 'SAVE' : 'OK'),
        ),
      ],
    );
  }
}
