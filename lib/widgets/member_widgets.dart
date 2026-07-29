import 'dart:io';
import 'package:flutter/material.dart';
import '../models/family_member.dart';
import '../theme/app_theme.dart';
import '../app_state.dart';

/// Circular avatar showing the member's photo if available,
/// or their initials on a colored background as fallback.
class MemberAvatar extends StatelessWidget {
  final FamilyMember member;
  final double radius;

  const MemberAvatar({super.key, required this.member, this.radius = 24});

  @override
  Widget build(BuildContext context) {
    final color = member.gender == Gender.male
        ? AppColors.maleColor
        : AppColors.femaleColor;

    // Show photo if available and file exists on disk.
    if (member.photoPath != null) {
      final file = File(member.photoPath!);
      if (file.existsSync()) {
        return CircleAvatar(
          radius: radius,
          backgroundImage: FileImage(file),
          backgroundColor: color.withOpacity(0.15),
        );
      }
    }

    // Fallback to initials.
    return CircleAvatar(
      radius: radius,
      backgroundColor: color.withOpacity(0.15),
      child: Text(
        member.initials,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.bold,
          fontSize: radius * 0.65,
        ),
      ),
    );
  }
}

class MemberListTile extends StatelessWidget {
  final FamilyMember member;
  final VoidCallback? onTap;
  final Widget? trailing;

  const MemberListTile({
    super.key,
    required this.member,
    this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: MemberAvatar(member: member),
      title: Text(appState.displayName(member), style: Theme.of(context).textTheme.labelLarge),
      subtitle: Text(
        member.dateOfBirth != null
            ? 'Born: ${member.dateOfBirth}'
            : 'Date of birth unknown',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
      trailing: trailing ?? Icon(Icons.chevron_right, color: AppColors.textLight),
      onTap: onTap,
    );
  }
}

class GenderBadge extends StatelessWidget {
  final Gender gender;
  const GenderBadge({super.key, required this.gender});

  @override
  Widget build(BuildContext context) {
    final isMale = gender == Gender.male;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: (isMale ? AppColors.maleColor : AppColors.femaleColor)
            .withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isMale ? Icons.male : Icons.female,
            size: 14,
            color: isMale ? AppColors.maleColor : AppColors.femaleColor,
          ),
          const SizedBox(width: 4),
          Text(
            isMale ? 'Male' : 'Female',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isMale ? AppColors.maleColor : AppColors.femaleColor,
            ),
          ),
        ],
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title, style: Theme.of(context).textTheme.headlineMedium),
          if (actionLabel != null)
            TextButton(
              onPressed: onAction,
              child: Text(actionLabel!,
                  style: const TextStyle(color: AppColors.accent)),
            ),
        ],
      ),
    );
  }
}
