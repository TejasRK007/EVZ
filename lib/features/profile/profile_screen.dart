import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:terron/core/theme/app_theme.dart';
import 'package:terron/core/widgets/terron_widgets.dart';
import 'package:terron/core/state/terron_state.dart';
import 'package:terron/core/services/firebase_service.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: TerronState.instance,
      builder: (context, _) {
        final state = TerronState.instance;

        return Scaffold(
          backgroundColor: TerronColors.darkBg,
          body: SafeArea(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  _buildHeader(context, state),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildStatsRow(state),
                        const SizedBox(height: 20),
                        _buildSection('Certifications & Traceability', [
                          _MenuItem(Icons.description_rounded, 'Environmental Dossiers', TerronColors.mint, () => context.push('/dossier')),
                          _MenuItem(Icons.local_shipping_rounded, 'Supply Chain Custody Passes', TerronColors.cyan, () => context.push('/supply-chain')),
                          _MenuItem(Icons.verified_user_rounded, 'EUDR Screening Audit Logs', TerronColors.amber, () => context.push('/verification')),
                          _MenuItem(Icons.co2_rounded, 'IPCC Carbon Ledger', TerronColors.emerald, () => context.push('/carbon-calculator')),
                        ]),
                        const SizedBox(height: 16),
                        _buildSection('Account & Security', [
                          _MenuItem(Icons.person_outline, 'Personal Profile (John Kamau)', TerronColors.mint, () {}),
                          _MenuItem(Icons.business_outlined, 'Cooperative: Tetu Farmers Co-op', TerronColors.cyan, () {}),
                          _MenuItem(Icons.badge_outlined, 'Accreditation: EUDR / Verified Producer', TerronColors.violet, () {}),
                        ]),
                        const SizedBox(height: 16),
                        _buildSection('System & Preferences', [
                          _MenuItem(Icons.notifications_outlined, 'Alerts & Deforestation Notifications', TerronColors.mint, () {}),
                          _MenuItem(Icons.language_rounded, 'Language: English (UK)', TerronColors.cyan, () {}),
                          _MenuItem(Icons.dark_mode_rounded, 'Theme: Dark Slate (Default)', TerronColors.violet, () {}),
                          _MenuItem(Icons.info_outline_rounded, 'About TERRON Platform', TerronColors.textSecondary, () {
                            showAboutDialog(
                              context: context,
                              applicationName: 'TERRON',
                              applicationVersion: 'v1.0.0 (Phase 2)',
                              applicationLegalese: '© 2024 TERRON Platform • EUDR Compliance & Carbon Insetting Engine',
                            );
                          }),
                        ]),
                        const SizedBox(height: 20),
                        TerronButton(
                          label: 'Sign Out',
                          onPressed: () async {
                            await FirebaseService.instance.signOut();
                            if (context.mounted) context.go('/login');
                          },
                          isOutlined: true,
                          icon: Icons.logout_rounded,
                          color: TerronColors.danger,
                        ),
                        const SizedBox(height: 28),
                        const Center(
                          child: Text(
                            'TERRON v1.0.0 • Phase 2 Verified',
                            style: TextStyle(color: TerronColors.textMuted, fontSize: 11),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context, TerronState state) {
    final initials = state.userName.trim().isNotEmpty
        ? state.userName.trim().split(' ').map((e) => e.isNotEmpty ? e[0].toUpperCase() : '').take(2).join()
        : 'TK';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [TerronColors.darkCard, TerronColors.darkSurface],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        border: const Border(bottom: BorderSide(color: TerronColors.darkBorder)),
      ),
      child: Column(
        children: [
          Stack(
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [TerronColors.emerald, TerronColors.teal]),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(color: TerronColors.emerald.withValues(alpha: 0.3), blurRadius: 20),
                  ],
                ),
                child: Center(
                  child: Text(initials, style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold)),
                ),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: TerronColors.mint,
                    shape: BoxShape.circle,
                    border: Border.all(color: TerronColors.darkBg, width: 2),
                  ),
                  child: const Icon(Icons.edit_rounded, color: Colors.white, size: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(state.userName, style: const TextStyle(color: TerronColors.textPrimary, fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(state.userEmail, style: const TextStyle(color: TerronColors.textSecondary, fontSize: 12)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              TerronBadge(label: state.userRole, color: TerronColors.mint),
              const TerronBadge(label: 'EUDR Registered', color: TerronColors.cyan),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatsRow(TerronState state) {
    return Row(
      children: [
        _statCard('Farms', '${state.farms.length}', Icons.agriculture_rounded, TerronColors.mint),
        const SizedBox(width: 10),
        _statCard('Verified', '${state.verifiedFarmsCount}', Icons.verified_rounded, TerronColors.cyan),
        const SizedBox(width: 10),
        _statCard('CO₂ t', state.totalCarbonOffsetTons.toStringAsFixed(0), Icons.co2_rounded, TerronColors.emerald),
      ],
    );
  }

  Widget _statCard(String label, String value, IconData icon, Color color) {
    return Expanded(
      child: TerronCard(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: Column(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(height: 4),
            Text(value, style: const TextStyle(color: TerronColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
            Text(label, style: const TextStyle(color: TerronColors.textMuted, fontSize: 10)),
          ],
        ),
      ),
    );
  }

  Widget _buildSection(String title, List<_MenuItem> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(title, style: const TextStyle(color: TerronColors.textSecondary, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.5)),
        ),
        TerronCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: items.asMap().entries.map((e) {
              final i = e.key;
              final item = e.value;
              return Column(
                children: [
                  InkWell(
                    onTap: item.onTap,
                    borderRadius: BorderRadius.circular(i == 0 ? 16 : (i == items.length - 1 ? 16 : 0)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: item.color.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(item.icon, color: item.color, size: 16),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(item.label, style: const TextStyle(color: TerronColors.textPrimary, fontSize: 13)),
                          ),
                          const Icon(Icons.chevron_right_rounded, color: TerronColors.textMuted, size: 18),
                        ],
                      ),
                    ),
                  ),
                  if (i < items.length - 1)
                    const Divider(height: 1, indent: 58, color: TerronColors.darkBorder),
                ],
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}

class _MenuItem {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  _MenuItem(this.icon, this.label, this.color, this.onTap);
}
