import 'package:flutter/material.dart';

import '../common.dart';
import '../routes.dart';
import '../shell.dart';

class ClientsPage extends StatelessWidget {
  const ClientsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return LandingPageScaffold(
      currentRoute: LandingRoutes.clients,
      children: [
        SectionHeader(title: l10n.clientsTitle, body: l10n.clientsIntro),
        const SizedBox(height: 30),
        Wrap(
          spacing: 20,
          runSpacing: 20,
          children: [
            GuideCard(
              icon: Icons.public,
              title: l10n.clientsWebTitle,
              body: l10n.clientsWebBody,
            ),
            GuideCard(
              icon: Icons.computer,
              title: l10n.clientsDesktopTitle,
              body: l10n.clientsDesktopBody,
            ),
            GuideCard(
              icon: Icons.smartphone,
              title: l10n.clientsMobileTitle,
              body: l10n.clientsMobileBody,
            ),
            GuideCard(
              icon: Icons.person_add_alt,
              title: l10n.clientsAccountsTitle,
              body: l10n.clientsAccountsBody,
              child: FilledButton.icon(
                onPressed: () =>
                    Navigator.of(context).pushNamed(LandingRoutes.downloads),
                icon: const Icon(Icons.download_outlined, size: 18),
                label: Text(l10n.clientsDownloadsAction),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
