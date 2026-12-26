import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/models/tax_models.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/app_theme.dart';
import '../audit/audit_log_page.dart';
import '../checklist/checklist_page.dart';
import '../companies/companies_page.dart';
import '../dashboard/dashboard_page.dart';
import '../explorer/explorer_page.dart';

class AppShell extends StatelessWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<AppController>();
    final user = ctrl.currentUser!;

    final navItems = const [
      (icon: Icons.dashboard_rounded, label: 'Dashboard'),
      (icon: Icons.folder_copy_rounded, label: 'Explorer Arsip'),
      (icon: Icons.business_rounded, label: 'Master PT / WP'),
      (icon: Icons.grid_on_rounded, label: 'Checklist 12 Bln'),
      (icon: Icons.history_rounded, label: 'Audit Log'),
    ];

    final page = switch (ctrl.selectedNavIndex) {
      0 => const DashboardPage(),
      1 => const ExplorerPage(),
      2 => const CompaniesPage(),
      3 => const ChecklistPage(),
      _ => const AuditLogPage(),
    };

    return Scaffold(
      body: Row(
        children: [
          // Sidebar
          Container(
            width: 248,
            color: AppTheme.sidebarBg,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.account_balance_rounded,
                      color: Color(0xFF2DD4BF),
                      size: 28,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'TaxVault',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          ),
                          Text(
                            'Arsip SPT & Bupot',
                            style: TextStyle(
                              color: AppTheme.sidebarText,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: ctrl.isDemoMode
                        ? const Color(0xFF78350F)
                        : const Color(0xFF064E3B),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    ctrl.isDemoMode ? 'Mode Demo Lokal' : 'Supabase Live',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 20),
                ...navItems.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final item = entry.value;
                  final selected = ctrl.selectedNavIndex == idx;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Material(
                      color: selected
                          ? AppTheme.primary.withValues(alpha: 0.25)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      child: ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        leading: Icon(
                          item.icon,
                          color: selected
                              ? const Color(0xFF5EEAD4)
                              : AppTheme.sidebarText,
                          size: 20,
                        ),
                        title: Text(
                          item.label,
                          style: TextStyle(
                            color: selected
                                ? Colors.white
                                : AppTheme.sidebarText,
                            fontWeight:
                                selected ? FontWeight.w600 : FontWeight.normal,
                            fontSize: 13,
                          ),
                        ),
                        onTap: () => ctrl.setNavIndex(idx),
                      ),
                    ),
                  );
                }),
                const Spacer(),
                if (ctrl.isDemoMode) ...[
                  const Text(
                    'Simulasi Role:',
                    style: TextStyle(color: AppTheme.sidebarText, fontSize: 11),
                  ),
                  const SizedBox(height: 4),
                  DropdownButton<AppRole>(
                    value: user.role,
                    isExpanded: true,
                    dropdownColor: AppTheme.sidebarBg,
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                    underline: const SizedBox.shrink(),
                    items: AppRole.values
                        .map((r) => DropdownMenuItem(
                              value: r,
                              child: Text(r.label),
                            ))
                        .toList(),
                    onChanged: (r) {
                      if (r != null) ctrl.switchDemoRole(r);
                    },
                  ),
                  const Divider(color: Color(0xFF334155)),
                ],
                Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: AppTheme.primary,
                      child: Text(
                        user.email.isNotEmpty
                            ? user.email[0].toUpperCase()
                            : 'U',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            user.role.label,
                            style: const TextStyle(
                              color: AppTheme.sidebarText,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Muat Ulang Data',
                      onPressed: ctrl.refreshAll,
                      icon: const Icon(
                        Icons.refresh_rounded,
                        color: AppTheme.sidebarText,
                        size: 18,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // Main content
          Expanded(
            child: Column(
              children: [
                if (ctrl.isLoading)
                  const LinearProgressIndicator(minHeight: 3),
                if (ctrl.errorMessage != null)
                  Container(
                    width: double.infinity,
                    color: AppTheme.statusEmptySoft,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 8,
                    ),
                    child: Text(
                      ctrl.errorMessage!,
                      style: const TextStyle(
                        color: AppTheme.statusEmpty,
                        fontSize: 12,
                      ),
                    ),
                  ),
                Expanded(child: page),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
