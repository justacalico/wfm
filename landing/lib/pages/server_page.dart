import 'package:flutter/material.dart';

import '../common.dart';
import '../routes.dart';
import '../shell.dart';

class ServerPage extends StatelessWidget {
  const ServerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return LandingPageScaffold(
      currentRoute: LandingRoutes.server,
      children: [
        SectionHeader(title: l10n.serverTitle, body: l10n.serverIntro),
        const SizedBox(height: 26),
        StepCard(
          number: 1,
          title: l10n.serverStepDockerTitle,
          body: l10n.serverStepDockerBody,
          child: CodeBlock(code: l10n.serverDockerCommand),
        ),
        const SizedBox(height: 14),
        StepCard(
          number: 2,
          title: l10n.serverStepOwnerTitle,
          body: l10n.serverStepOwnerBody,
        ),
        const SizedBox(height: 14),
        StepCard(
          number: 3,
          title: l10n.serverStepStorageTitle,
          body: l10n.serverStepStorageBody,
        ),
        const SizedBox(height: 14),
        StepCard(
          number: 4,
          title: l10n.serverStepRenderTitle,
          body: l10n.serverStepRenderBody,
        ),
        const SizedBox(height: 34),
        Wrap(
          spacing: 20,
          runSpacing: 20,
          children: [
            GuideCard(
              icon: Icons.inventory_2_outlined,
              title: l10n.serverComposeTitle,
              body: l10n.serverComposeBody,
              child: CodeBlock(code: l10n.serverComposeCommand),
            ),
            GuideCard(
              icon: Icons.storage_outlined,
              title: l10n.serverTruenasTitle,
              body: l10n.serverTruenasBody,
            ),
            GuideCard(
              icon: Icons.group_add_outlined,
              title: l10n.serverNextTitle,
              body: l10n.serverNextBody,
              child: FilledButton.tonalIcon(
                onPressed: () =>
                    Navigator.of(context).pushNamed(LandingRoutes.clients),
                icon: const Icon(Icons.arrow_forward, size: 17),
                label: Text(l10n.navClients),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
