import 'dart:math' as math;
import 'package:flutter/material.dart';

class AiWorkspaceVisual extends StatefulWidget {
  const AiWorkspaceVisual({super.key});

  @override
  State<AiWorkspaceVisual> createState() => _AiWorkspaceVisualState();
}

class _AiWorkspaceVisualState extends State<AiWorkspaceVisual>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion;
  double _tiltX = -.035;
  double _tiltY = .025;
  int _selectedNode = 0;
  bool _reduceMotion = false;

  static const _nodes = <({String title, String subtitle, IconData icon})>[
    (title: 'Analyze', subtitle: 'Business signals', icon: Icons.insights_rounded),
    (title: 'Plan', subtitle: 'Suggested actions', icon: Icons.account_tree_rounded),
    (title: 'Execute', subtitle: 'Approval required', icon: Icons.bolt_rounded),
  ];

  @override
  void initState() {
    super.initState();
    _motion = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
    )..repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    if (_reduceMotion == reduceMotion) return;
    _reduceMotion = reduceMotion;
    if (_reduceMotion) {
      _motion.stop();
      _motion.value = 0;
    } else if (!_motion.isAnimating) {
      _motion.repeat();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final nodes = isArabic
        ? const <({String title, String subtitle, IconData icon})>[
            (title: 'تحليل', subtitle: 'مؤشرات الأعمال', icon: Icons.insights_rounded),
            (title: 'تخطيط', subtitle: 'الإجراءات المقترحة', icon: Icons.account_tree_rounded),
            (title: 'تنفيذ', subtitle: 'يتطلب موافقة', icon: Icons.bolt_rounded),
          ]
        : _nodes;
    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: colors.outlineVariant.withOpacity(.75)),
      ),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              colors.surface,
              colors.surfaceContainerHighest.withOpacity(.72),
            ],
          ),
        ),
        padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: colors.primary.withOpacity(.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.hub_rounded, color: colors.primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isArabic ? 'مساحة عمل الذكاء الاصطناعي' : 'AI WORKSPACE',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.1,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isArabic ? 'مساحة تفاعلية للتحليل واتخاذ القرار' : 'Interactive intelligence space',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.threed_rotation_rounded, color: colors.secondary),
              ],
            ),
            const SizedBox(height: 12),
            GestureDetector(
              onPanUpdate: (details) {
                setState(() {
                  _tiltY = (_tiltY + details.delta.dx * .0012).clamp(-.18, .18).toDouble();
                  _tiltX = (_tiltX - details.delta.dy * .0012).clamp(-.16, .16).toDouble();
                });
              },
              child: SizedBox(
                height: 218,
                width: double.infinity,
                child: AnimatedBuilder(
                  animation: _motion,
                  builder: (context, child) {
                    final phase = _reduceMotion ? 0.0 : _motion.value * math.pi * 2;
                    final transform = Matrix4.identity()
                      ..setEntry(3, 2, .0014)
                      ..rotateX(_tiltX + (_reduceMotion ? 0 : math.sin(phase) * .018))
                      ..rotateY(_tiltY + (_reduceMotion ? 0 : math.cos(phase) * .025));
                    return Transform(
                      alignment: Alignment.center,
                      transform: transform,
                      child: child,
                    );
                  },
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            gradient: RadialGradient(
                              center: const Alignment(-.35, -.55),
                              radius: 1.1,
                              colors: [
                                colors.primary.withOpacity(.18),
                                colors.secondary.withOpacity(.07),
                                colors.surface.withOpacity(.05),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 12,
                        right: 12,
                        top: 22,
                        bottom: 18,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: colors.primary.withOpacity(.2)),
                            boxShadow: [
                              BoxShadow(
                                color: colors.primary.withOpacity(.09),
                                blurRadius: 24,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 24,
                        right: 24,
                        top: 48,
                        child: CustomPaint(
                          size: const Size(300, 100),
                          painter: _WorkspaceLinksPainter(
                            color: colors.primary.withOpacity(.55),
                          ),
                        ),
                      ),
                      for (var i = 0; i < nodes.length; i++)
                        Positioned(
                          left: i == 0 ? 2 : null,
                          right: i == 2 ? 2 : null,
                          top: i == 1 ? 7 : 72,
                          child: _WorkspaceNode(
                            title: nodes[i].title,
                            subtitle: nodes[i].subtitle,
                            icon: nodes[i].icon,
                            selected: _selectedNode == i,
                            onTap: () => setState(() => _selectedNode = i),
                          ),
                        ),
                      Align(
                        alignment: Alignment.center,
                        child: Container(
                          width: 66,
                          height: 66,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: colors.primary,
                            border: Border.all(color: colors.surface, width: 5),
                            boxShadow: [
                              BoxShadow(
                                color: colors.primary.withOpacity(.35),
                                blurRadius: 24,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.auto_awesome_rounded,
                            color: Colors.white,
                            size: 29,
                          ),
                        ),
                      ),
                      Positioned(
                        right: 12,
                        bottom: 4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                          decoration: BoxDecoration(
                            color: colors.surface.withOpacity(.92),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: colors.outlineVariant),
                          ),
                          child: Text(
                            isArabic ? 'اسحب للتدوير' : 'DRAG TO ROTATE',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontSize: 8,
                              fontWeight: FontWeight.w900,
                              letterSpacing: .7,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 9),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: Row(
                key: ValueKey(_selectedNode),
                children: [
                  Icon(nodes[_selectedNode].icon, size: 17, color: colors.primary),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      '${nodes[_selectedNode].title} • ${nodes[_selectedNode].subtitle}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    isArabic ? 'محدد' : 'SELECTED',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w900,
                      fontSize: 9,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WorkspaceNode extends StatelessWidget {
  const _WorkspaceNode({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: '$title. $subtitle',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(13),
          child: AnimatedContainer(
            duration: MediaQuery.of(context).disableAnimations
                ? Duration.zero
                : const Duration(milliseconds: 180),
          width: 112,
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: colors.surface.withOpacity(.96),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 1.6 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: colors.shadow.withOpacity(selected ? .13 : .06),
                blurRadius: selected ? 15 : 8,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: colors.primary),
              const SizedBox(height: 5),
              Text(title, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 8, color: colors.onSurfaceVariant),
              ),
            ],
          ),
          ),
        ),
      ),
    );
  }
}

class _WorkspaceLinksPainter extends CustomPainter {
  const _WorkspaceLinksPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..moveTo(0, size.height * .25)
      ..quadraticBezierTo(size.width * .25, size.height * .25, size.width * .5, size.height * .5)
      ..quadraticBezierTo(size.width * .75, size.height * .75, size.width, size.height * .75);
    canvas.drawPath(path, paint);
    final dotPaint = Paint()..color = color..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(size.width * .5, size.height * .5), 3, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _WorkspaceLinksPainter oldDelegate) =>
      oldDelegate.color != color;
}
