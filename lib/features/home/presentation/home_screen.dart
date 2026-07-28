import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_spacing.dart';
import 'widgets/greeting_header.dart';
import 'widgets/gemma_download_banner.dart';
import 'widgets/learning_progress_card.dart';
import 'widgets/recent_abilities_section.dart';
import 'widgets/recent_activity_feed.dart';
import 'widgets/new_ability_fab.dart';

/// The home screen — the main dashboard of Apprentice AI.
///
/// Shows greeting, status, Gemma 4 download prompt, recent abilities,
/// learning progress, and recent activity.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: AppSpacing.xl),
                const GreetingHeader()
                    .animate()
                    .fadeIn(duration: 600.ms, curve: Curves.easeOut)
                    .slideY(begin: 0.05, end: 0, duration: 600.ms),
                const SizedBox(height: AppSpacing.md),

                // Gemma 4 On-Device Model Download & Status Banner
                const GemmaDownloadBanner(),

                const SizedBox(height: AppSpacing.sectionGap),
                NewAbilityFab(onPressed: () {
                  context.go('/teach');
                })
                    .animate()
                    .fadeIn(
                        duration: 600.ms,
                        delay: 100.ms,
                        curve: Curves.easeOut)
                    .slideY(begin: 0.05, end: 0, duration: 600.ms),
                const SizedBox(height: AppSpacing.sectionGap),
                const LearningProgressCard()
                    .animate()
                    .fadeIn(
                        duration: 600.ms,
                        delay: 200.ms,
                        curve: Curves.easeOut)
                    .slideY(begin: 0.05, end: 0, duration: 600.ms),
                const SizedBox(height: AppSpacing.sectionGap),
                const RecentAbilitiesSection()
                    .animate()
                    .fadeIn(
                        duration: 600.ms,
                        delay: 300.ms,
                        curve: Curves.easeOut)
                    .slideY(begin: 0.05, end: 0, duration: 600.ms),
                const SizedBox(height: AppSpacing.sectionGap),
                const RecentActivityFeed()
                    .animate()
                    .fadeIn(
                        duration: 600.ms,
                        delay: 400.ms,
                        curve: Curves.easeOut)
                    .slideY(begin: 0.05, end: 0, duration: 600.ms),
                // Bottom padding for nav bar.
                const SizedBox(height: 120),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
