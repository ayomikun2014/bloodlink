import 'package:bloodlink/widgets/app_scaffold.dart';
// ============================================================================
// lib/views/donor/donor_requests_screen.dart
//
// Scrollable listing of all compatible requests matching the donor's blood type.
// Handles refreshing states, list counts, and empty records gracefully.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:bloodlink/core/routing/app_routes.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/providers/auth_provider.dart';
import 'package:bloodlink/providers/request_provider.dart';
import 'package:bloodlink/views/donor/request_card.dart';
import 'package:bloodlink/widgets/empty_state.dart';

/// Full lists page mapping all compatible blood requests.
class DonorRequestsScreen extends StatelessWidget {
  const DonorRequestsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    final requestProvider = context.watch<RequestProvider>();

    return AppScaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Compatible Requests'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            if (user.isNotEmpty) {
              await context.read<AuthProvider>().refreshUser();
              if (context.mounted) {
                final updatedUser = context.read<AuthProvider>().currentUser;
                context.read<RequestProvider>().startDonorRequestsStream(
                  updatedUser.bloodGroup,
                );
              }
            }
          },
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500.0),
              child: requestProvider.donorRequests.isEmpty
                  ? const SingleChildScrollView(
                      physics: AlwaysScrollableScrollPhysics(),
                      child: EmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'No Compatible Requests',
                        message:
                            'There are currently no active blood requests compatible with your group in your area.',
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Text(
                            'Active requests matching your blood group (${user.bloodGroup}):',
                            style: AppTypography.bodyMd,
                          ),
                        ),
                        Expanded(
                          child: ListView.separated(
                            padding: const EdgeInsets.only(
                              left: AppSpacing.lg,
                              right: AppSpacing.lg,
                              bottom: AppSpacing.lg,
                            ),
                            itemCount: requestProvider.donorRequests.length,
                            separatorBuilder: (context, index) =>
                                AppSpacing.gapMd,
                            itemBuilder: (context, index) {
                              final request =
                                  requestProvider.donorRequests[index];
                              return RequestCard(
                                request: request,
                                onTap: () {
                                  requestProvider.selectRequest(request);
                                  Navigator.of(
                                    context,
                                  ).pushNamed(AppRoutes.requestDetail);
                                },
                              );
                            },
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
