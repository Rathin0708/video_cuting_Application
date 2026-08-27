import 'package:flutter/material.dart';

/// Common layout for each step of the wizard: a title, scrollable body,
/// and a bottom action bar with Back/Next. Screens supply their own body
/// content and decide whether Next is enabled.
class WizardScaffold extends StatelessWidget {
  const WizardScaffold({
    super.key,
    required this.title,
    required this.body,
    this.onNext,
    this.nextLabel = 'Continue',
    this.showBack = true,
  });

  final String title;
  final Widget body;
  final VoidCallback? onNext;
  final String nextLabel;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final borderColor = Theme.of(context).colorScheme.outlineVariant;
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: borderColor),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          child: body,
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: borderColor))),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (showBack)
                OutlinedButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: const Text('Back'),
                )
              else
                const SizedBox.shrink(),
              FilledButton(
                onPressed: onNext,
                child: Text(nextLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
