import 'package:flutter/material.dart';

import '../theme/tamam_theme.dart';
import 'ornament.dart';

/// Scrolling page content with the same margins everywhere, under an optional
/// emerald header: either [title] with [headerDetail], or a custom [header].
class PageBody extends StatelessWidget {
  const PageBody({
    super.key,
    this.title,
    this.headerDetail,
    this.header,
    required this.children,
  });

  final String? title;
  final Widget? headerDetail;
  final Widget? header;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      children: [
        if (header != null)
          header!
        else if (title != null)
          HeroPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PageTitle(title!, color: TamamColors.onHero),
                if (headerDetail != null) ...[
                  const SizedBox(height: 16),
                  headerDetail!,
                ],
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: SizedBox(
                width: double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: children,
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class PageTitle extends StatelessWidget {
  const PageTitle(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: TextStyle(
        color: color ?? context.tamam.text,
        fontSize: 26,
        fontWeight: FontWeight.w500,
      ),
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 28, bottom: 4),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: TextStyle(color: context.tamam.muted, fontSize: 14),
      ),
    ),
  );
}

/// Small secondary text.
class Note extends StatelessWidget {
  const Note(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(color: context.tamam.muted, fontSize: 14, height: 1.45),
  );
}

void showMessage(BuildContext context, Object message) =>
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message.toString().replaceFirst('Exception: ', '')),
      ),
    );
