import 'package:flutter/material.dart';

import '../common.dart';
import '../routes.dart';
import '../shell.dart';

class DeploymentPage extends StatelessWidget {
  const DeploymentPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return LandingPageScaffold(
      currentRoute: LandingRoutes.deployment,
      children: [
        SectionHeader(title: l10n.deploymentTitle, body: l10n.deploymentIntro),
        const SizedBox(height: 30),
        Wrap(
          spacing: 20,
          runSpacing: 20,
          children: [
            GuideCard(
              icon: Icons.https_outlined,
              title: l10n.deploymentProxyTitle,
              body: l10n.deploymentProxyBody,
            ),
            GuideCard(
              icon: Icons.dns_outlined,
              title: l10n.deploymentDatabaseTitle,
              body: l10n.deploymentDatabaseBody,
            ),
            GuideCard(
              icon: Icons.cloud_outlined,
              title: l10n.deploymentStorageTitle,
              body: l10n.deploymentStorageBody,
            ),
            GuideCard(
              icon: Icons.backup_outlined,
              title: l10n.deploymentBackupTitle,
              body: l10n.deploymentBackupBody,
            ),
            GuideCard(
              icon: Icons.system_update_alt,
              title: l10n.deploymentUpdateTitle,
              body: l10n.deploymentUpdateBody,
              child: CodeBlock(code: l10n.deploymentUpdateCommand),
            ),
            GuideCard(
              icon: Icons.video_library_outlined,
              title: l10n.deploymentYoutubeTitle,
              body: l10n.deploymentYoutubeBody,
            ),
          ],
        ),
        const SizedBox(height: 34),
        Card(
          elevation: 0,
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.deploymentChecklistTitle,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                ChecklistItem(text: l10n.deploymentChecklistOne),
                ChecklistItem(text: l10n.deploymentChecklistTwo),
                ChecklistItem(text: l10n.deploymentChecklistThree),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
