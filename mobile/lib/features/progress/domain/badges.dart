import 'package:flutter/material.dart';

import '../../profile/data/user_profile_repository.dart';

/// Milestone badge computed strictly from real local learning data (no fake data).
class LingoBadge {
  final String id;
  final String titleVi;
  final String descriptionVi;
  final IconData icon;
  final bool unlocked;

  const LingoBadge({
    required this.id,
    required this.titleVi,
    required this.descriptionVi,
    required this.icon,
    required this.unlocked,
  });
}

/// Evaluates the 6 foundational learner milestones for MVP v1.0.
class BadgeEvaluator {
  const BadgeEvaluator._();

  static List<LingoBadge> evaluate({
    required UserProfile profile,
    required int learnedWordsCount,
    required int reportCount,
  }) {
    return List.unmodifiable([
      LingoBadge(
        id: 'onboarding_done',
        titleVi: 'Khởi đầu vững vàng',
        descriptionVi: 'Hoàn thành bước làm quen ban đầu',
        icon: Icons.flag_rounded,
        unlocked: profile.onboardingCompleted,
      ),
      LingoBadge(
        id: 'vocab_10',
        titleVi: '10 từ đầu tiên',
        descriptionVi: 'Học ít nhất 10 từ vựng A1–A2',
        icon: Icons.looks_one_rounded,
        unlocked: learnedWordsCount >= 10,
      ),
      LingoBadge(
        id: 'vocab_50',
        titleVi: '50 từ quen mặt',
        descriptionVi: 'Học ít nhất 50 từ vựng A1–A2',
        icon: Icons.workspace_premium_rounded,
        unlocked: learnedWordsCount >= 50,
      ),
      LingoBadge(
        id: 'to_be_master',
        titleVi: 'Thạo động từ to be',
        descriptionVi: 'Hoàn thành 1 lượt luyện am / is / are',
        icon: Icons.auto_stories_rounded,
        unlocked: profile.toBeCompleted,
      ),
      LingoBadge(
        id: 'streak_3',
        titleVi: '3 ngày liên tiếp',
        descriptionVi: 'Giữ chuỗi học đều đặn từ 3 ngày trở lên',
        icon: Icons.local_fire_department_rounded,
        unlocked: profile.streakCount >= 3,
      ),
      LingoBadge(
        id: 'first_ai_call',
        titleVi: 'Lần đầu gọi AI',
        descriptionVi: 'Hoàn thành 1 phiên gọi AI luyện nói',
        icon: Icons.video_call_rounded,
        unlocked: profile.aiCallCompleted || reportCount >= 1,
      ),
    ]);
  }
}
