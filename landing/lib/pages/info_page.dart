import 'package:flutter/material.dart';

import '../common.dart';
import '../routes.dart';
import '../shell.dart';

class InfoPage extends StatelessWidget {
  const InfoPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return LandingPageScaffold(
      currentRoute: LandingRoutes.info,
      children: [
        SectionHeader(title: l10n.infoTitle, body: l10n.infoIntro),
        const SizedBox(height: 34),
        Wrap(
          spacing: 20,
          runSpacing: 20,
          children: [
            GuideCard(
              icon: Icons.movie_creation_outlined,
              title: l10n.infoEditorsTitle,
              body: l10n.infoEditorsBody,
            ),
            GuideCard(
              icon: Icons.account_tree_outlined,
              title: l10n.infoWorkflowTitle,
              body: l10n.infoWorkflowBody,
            ),
            GuideCard(
              icon: Icons.badge_outlined,
              title: l10n.infoRolesTitle,
              body: l10n.infoRolesBody,
            ),
            GuideCard(
              icon: Icons.admin_panel_settings_outlined,
              title: l10n.infoControlTitle,
              body: l10n.infoControlBody,
            ),
            GuideCard(
              icon: Icons.folder_copy_outlined,
              title: l10n.featureMediaTitle,
              body: l10n.featureMediaBody,
            ),
            GuideCard(
              icon: Icons.rocket_launch_outlined,
              title: l10n.featureRenderTitle,
              body: l10n.featureRenderBody,
            ),
          ],
        ),
        const SizedBox(height: 34),
        Card(
          elevation: 0,
          color: Theme.of(context).colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.school_outlined,
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.featureSchoolBody,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                      height: 1.55,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
