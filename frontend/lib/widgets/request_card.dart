import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/help_request.dart';
import '../theme/aegis_theme.dart';

class RequestCard extends StatelessWidget {
  final HelpRequest request;
  final VoidCallback onTap;

  const RequestCard({
    super.key,
    required this.request,
    required this.onTap,
  });

  String _relativeTime(DateTime createdAt) {
    final diff = DateTime.now().difference(createdAt.toLocal());
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return DateFormat('MMM d').format(createdAt.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    final urgencyColor = AegisTheme.urgencyColor(request.urgency);
    final catColor = AegisTheme.categoryColor(request.category);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: request.urgency == 'critical'
              ? urgencyColor.withValues(alpha: 0.35)
              : const Color(0xFFDFEAEC),
          width: request.urgency == 'critical' ? 1.4 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0E2428).withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 6, color: urgencyColor),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    catColor.withValues(alpha: 0.18),
                                    catColor.withValues(alpha: 0.08),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                AegisTheme.categoryIcon(request.category),
                                color: catColor,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    AegisTheme.categoryLabel(request.category),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: catColor,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${request.requesterName} • ${_relativeTime(request.createdAt)}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AegisTheme.inkMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: urgencyColor,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (request.urgency == 'critical')
                                    Container(
                                      width: 6,
                                      height: 6,
                                      margin: const EdgeInsets.only(right: 5),
                                      decoration: const BoxDecoration(
                                        color: Colors.white,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  Text(
                                    request.urgency.toUpperCase(),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          request.title,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AegisTheme.inkDark,
                            height: 1.25,
                          ),
                        ),
                        if (request.description.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            request.description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              color: Color(0xFF425B60),
                              height: 1.35,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            if (request.distanceKm != null)
                              _InfoChip(
                                icon: Icons.near_me_rounded,
                                label:
                                    '${request.distanceKm!.toStringAsFixed(1)} km away',
                                color: AegisTheme.primaryTeal,
                              ),
                            if (request.mediaType == 'video')
                              const _InfoChip(
                                icon: Icons.play_circle_filled_rounded,
                                label: 'Video SOS',
                                color: Color(0xFF6B4E9B),
                              ),
                            if (request.mediaType == 'audio')
                              const _InfoChip(
                                icon: Icons.graphic_eq_rounded,
                                label: 'Voice SOS',
                                color: Color(0xFF00695C),
                              ),
                            _InfoChip(
                              icon: request.iAmHelping
                                  ? Icons.check_circle_rounded
                                  : Icons.people_alt_rounded,
                              label: request.iAmHelping
                                  ? 'You + ${request.helpersCount - 1 < 0 ? 0 : request.helpersCount - 1} helping'
                                  : '${request.helpersCount} coming to help',
                              color: request.iAmHelping
                                  ? AegisTheme.safeGreen
                                  : const Color(0xFF455A64),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _InfoChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
