import 'package:flutter/material.dart';
import 'package:pets/app/global_widgets/pet_icon.dart';

class PetCard extends StatelessWidget {
  const PetCard({
    super.key,
    required this.name,
    required this.onCardClick,
    this.animal,
    this.imageUrl,
  });

  final String name;
  final VoidCallback onCardClick;
  final String? animal;
  final String? imageUrl;

  static const _peach = Color(0xFFffdec8);

  Widget _placeholder() => ColoredBox(
        color: _peach,
        child: Image.asset(
          'assets/images/dog.png',
          fit: BoxFit.contain,
          alignment: Alignment.centerRight,
          excludeFromSemantics: true,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final photo = imageUrl;
    return Container(
      margin: const EdgeInsets.all(20),
      height: 150,
      decoration: BoxDecoration(
        border: Border.all(color: Colors.black, width: 3),
        borderRadius: BorderRadius.circular(25),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (photo == null || photo.isEmpty)
              _placeholder()
            else
              Image.network(
                photo,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (context, error, stackTrace) => _placeholder(),
              ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: 120,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.7),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 10,
              left: 10,
              right: 10,
              child: Row(
                children: [
                  if (animal case final iconName?)
                    PetIcon(color: _peach, iconName: iconName)
                  else
                    const CircleAvatar(
                      backgroundColor: _peach,
                      foregroundColor: Color(0xFF4b3306),
                      child: Icon(Icons.pets, size: 20),
                    ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _peach,
                        fontSize: 25,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: InkWell(onTap: onCardClick),
            ),
          ],
        ),
      ),
    );
  }
}
