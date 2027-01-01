// lib/widgets/map_square_button.dart (MIDA FIXA CORPORATIVA DE 56PX)
import 'package:flutter/material.dart';
import 'package:strack_rec/theme/app_colors.dart';

enum MapButtonStyle {
  control, // 🛠️ Superiors: Fons color de l'App (AppColors.primary), icona blanca.
  action, // 🔴 Inferiors: Fons color de l'App (AppColors.primary), icona vermella elèctrica.
}

class MapSquareButton extends StatelessWidget {
  final IconData? icon;
  final Widget? child;
  final VoidCallback? onTap;
  final MapButtonStyle style;
  final double size;
  final bool circular;

  const MapSquareButton({
    super.key,
    this.icon,
    this.child,
    this.onTap,
    this.style =
        MapButtonStyle.control, // Per defecte és el control superior de marca
    this.size = 56.0,
    this.circular = false,
  });

  @override
  Widget build(BuildContext context) {
    final bool isAction = style == MapButtonStyle.action;
    final double currentRadius = circular
        ? size / 2
        : (isAction ? 18.0 : 16.0);
    final double iconSize = circular
        ? (isAction ? 22 : 20)
        : (isAction ? 26 : 24);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        // 🟢 TOTS ELS BOTONS DEL MAPA COMPARTEIXEN ARA EL MATEIX FONS SÒLID CORPORATIU
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(currentRadius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(isAction ? 35 : 25),
            blurRadius: isAction ? 8 : 6,
            offset: Offset(0, isAction ? 3 : 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(currentRadius),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Center(
              child:
                  child ??
                  (icon != null
                      ? Icon(
                          icon,
                          // 🟢 Superiors: Icona blanca | 🔴 Inferiors: Vermell elèctric d'acció/gravació
                          color: isAction ? AppColors.redAlert : Colors.white,
                          size: iconSize,
                        )
                      : const SizedBox.shrink()),
            ),
          ),
        ),
      ),
    );
  }
}
