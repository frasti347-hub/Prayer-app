import 'package:flutter/material.dart';

import '../data/legal_documents.dart';
import '../widgets/artwork_page.dart';

/// Shows the terms or the privacy policy.
class LegalScreen extends StatelessWidget {
  const LegalScreen({required this.document, super.key});

  final LegalDocument document;

  @override
  Widget build(BuildContext context) => ArtworkPage(
    title: document.title,
    subtitle: 'Last updated $legalUpdated',
    showBack: true,
    body: (context) {
      final text = Theme.of(context).textTheme.bodyMedium
          ?.copyWith(height: 1.45);
      Widget paragraph(String value) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(value, style: text),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(document.intro, style: text),
          ),
          for (final section in document.sections)
            PageSection(
              title: section.heading,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final p in section.paragraphs) paragraph(p),
                    ],
                  ),
                ),
              ],
            ),
        ],
      );
    },
  );
}
