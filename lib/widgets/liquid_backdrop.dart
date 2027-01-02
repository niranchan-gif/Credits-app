import 'dart:ui' as ui;
import 'package:flutter/material.dart';

/// A genuine live backdrop refraction filter on Impeller. Other renderers
/// keep a clipped frosted blur, so the navigation remains usable everywhere.
class LiquidBackdrop extends StatelessWidget {
  final double radius;
  final double strength;
  final double softness;
  final double fallbackBlur;
  final Widget child;

  const LiquidBackdrop({
    super.key,
    required this.radius,
    required this.strength,
    this.softness = 0.025,
    this.fallbackBlur = 16,
    required this.child,
  });

  static Future<ui.FragmentProgram>? _programFuture;
  static bool _reported = false;

  static Future<ui.FragmentProgram> _loadProgram() async {
    final program =
        await ui.FragmentProgram.fromAsset('shaders/liquid_lens.frag');
    return program;
  }

  @override
  Widget build(BuildContext context) {
    // Blur before bending light, not afterwards. Ledger letters are removed
    // from the sampled texture, leaving only the underlying colors and light.
    final frostSigma = fallbackBlur.clamp(16.0, 28.0);
    final fallback = ui.ImageFilter.blur(
      sigmaX: frostSigma,
      sigmaY: frostSigma,
      tileMode: ui.TileMode.clamp,
    );
    Widget surface(ui.ImageFilter filter) => ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: BackdropFilter(filter: filter, child: child),
        );
    if (!ui.ImageFilter.isShaderFilterSupported) return surface(fallback);

    return FutureBuilder<ui.FragmentProgram>(
      future: _programFuture ??= _loadProgram(),
      builder: (context, snapshot) {
        final program = snapshot.data;
        if (program == null) return surface(fallback);
        try {
          final shader = program.fragmentShader();
          // Slots 0/1 are automatically populated with the input dimensions.
          shader.setFloat(2, strength);
          shader.setFloat(3, 0.96);
          shader.setFloat(4, softness);
          final filtered = ui.ImageFilter.compose(
            outer: ui.ImageFilter.shader(shader),
            inner: fallback,
          );
          if (!_reported) {
            _reported = true;
            debugPrint(
                'Credits liquid glass: frosted live backdrop refraction active');
          }
          return surface(filtered);
        } catch (_) {
          return surface(fallback);
        }
      },
    );
  }
}
