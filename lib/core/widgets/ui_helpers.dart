import 'package:material_ui/material_ui.dart';

import '../../app/localization/generated/app_localizations.dart';
import '../database/app_database.dart';
import '../errors/app_exception.dart';

void showErrorSnack(BuildContext context, Object error) {
  final message = error is AppException
      ? error.message
      : AppLocalizations.of(context).errorGeneric;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  final l = AppLocalizations.of(context);
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(l.ok),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Scrolls the first field showing a validation error into view and focuses
/// it, so a failed Save never looks like a dead button. Call after
/// `validate()` returns false; [root] is any context above the fields.
void revealFirstFormError(BuildContext root) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!root.mounted) return;
    FormFieldState<Object?>? first;
    void visit(Element element) {
      if (first != null) return;
      if (element is StatefulElement &&
          element.state is FormFieldState &&
          (element.state as FormFieldState).hasError) {
        first = element.state as FormFieldState<Object?>;
        return;
      }
      element.visitChildren(visit);
    }

    root.visitChildElements(visit);
    final field = first;
    if (field == null || !field.mounted) return;
    Scrollable.ensureVisible(
      field.context,
      alignment: 0.15,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
    FocusNode? node;
    void findFocus(Element element) {
      if (node != null) return;
      final widget = element.widget;
      if (widget is EditableText) {
        node = widget.focusNode;
        return;
      }
      element.visitChildren(findFocus);
    }

    (field.context as Element).visitChildren(findFocus);
    node?.requestFocus();
  });
}

/// Asks before throwing away unsaved input. True means discard.
Future<bool> confirmDiscardChanges(BuildContext context) async {
  final l = AppLocalizations.of(context);
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l.discardChangesTitle),
      content: Text(l.discardChangesMessage),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(l.keepEditing),
        ),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(ctx).colorScheme.error,
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(l.discard),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Guards a form route: while [dirty], system Back, the close button and
/// Cancel (when they call `Navigator.maybePop`) ask before discarding.
class UnsavedChangesGuard extends StatelessWidget {
  const UnsavedChangesGuard({
    super.key,
    required this.dirty,
    required this.child,
  });

  final bool dirty;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await confirmDiscardChanges(context)) navigator.pop(result);
      },
      child: child,
    );
  }
}

/// [UnsavedChangesGuard] for dialog forms built on plain controllers: the
/// form counts as changed once any controller differs from its first value.
class ControllersGuard extends StatefulWidget {
  const ControllersGuard({
    super.key,
    required this.controllers,
    required this.child,
  });

  final List<TextEditingController> controllers;
  final Widget child;

  @override
  State<ControllersGuard> createState() => _ControllersGuardState();
}

class _ControllersGuardState extends State<ControllersGuard> {
  late final List<String> _initial = [
    for (final c in widget.controllers) c.text,
  ];

  bool get _dirty =>
      [for (final (i, c) in widget.controllers.indexed) c.text != _initial[i]]
          .any((changed) => changed);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(widget.controllers),
      builder: (context, child) =>
          UnsavedChangesGuard(dirty: _dirty, child: child!),
      child: widget.child,
    );
  }
}

/// Disposes dialog controllers after the route's reverse transition finishes.
void disposeControllersLater(Iterable<TextEditingController> controllers) {
  Future<void>.delayed(const Duration(milliseconds: 400), () {
    for (final controller in controllers) {
      controller.dispose();
    }
  });
}

/// Display name for a payment method. The built-in cash and credit methods
/// follow the app language; methods the owner named keep their own name.
String paymentMethodLabel(PaymentMethod method, AppLocalizations l) =>
    switch (method.kind) {
      'cash' => l.cash,
      'credit' => l.utang,
      _ => method.name,
    };
