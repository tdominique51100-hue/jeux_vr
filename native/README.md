# Structure souple

- `src/soft.hpp`, `src/soft.cpp` : le solveur, sans dépendance à Godot. Treillis de nœuds et de poutres élastoplastiques, roues, pneus, contacts.
- `src/bind.cpp` : la classe `MondeSouple` utilisée par `sim/soft_car.gd` et `view/soft_view.gd`.

La bibliothèque est liée à godot-cpp, sous licence MIT, © Godot Engine contributors.
