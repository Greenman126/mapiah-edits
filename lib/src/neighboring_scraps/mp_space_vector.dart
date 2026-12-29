// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda

/// A position or a displacement in the cave, in metres: to the east, to the
/// north and up.
class MPSpaceVector {
  static const MPSpaceVector zero = MPSpaceVector(0, 0, 0);

  final double x;

  final double y;

  final double z;

  const MPSpaceVector(this.x, this.y, this.z);

  MPSpaceVector operator +(MPSpaceVector other) =>
      MPSpaceVector(x + other.x, y + other.y, z + other.z);

  MPSpaceVector operator -(MPSpaceVector other) =>
      MPSpaceVector(x - other.x, y - other.y, z - other.z);

  MPSpaceVector operator -() => MPSpaceVector(-x, -y, -z);

  MPSpaceVector operator *(double factor) =>
      MPSpaceVector(x * factor, y * factor, z * factor);

  double dot(MPSpaceVector other) =>
      (x * other.x) + (y * other.y) + (z * other.z);
}

/// A symmetric 3 x 3 matrix, such as how sure a displacement is (its
/// covariance), or how much it weighs (the inverse of that).
class MPSymmetricMatrix {
  static const MPSymmetricMatrix zero = MPSymmetricMatrix(0, 0, 0, 0, 0, 0);

  final double xx;

  final double yy;

  final double zz;

  final double xy;

  final double xz;

  final double yz;

  const MPSymmetricMatrix(this.xx, this.yy, this.zz, this.xy, this.xz, this.yz);

  const MPSymmetricMatrix.uniform(double value)
    : this(value, value, value, 0, 0, 0);

  /// The one of an error of standard deviation 1 along [vector].
  MPSymmetricMatrix.along(MPSpaceVector vector)
    : this(
        vector.x * vector.x,
        vector.y * vector.y,
        vector.z * vector.z,
        vector.x * vector.y,
        vector.x * vector.z,
        vector.y * vector.z,
      );

  MPSymmetricMatrix operator +(MPSymmetricMatrix other) => MPSymmetricMatrix(
    xx + other.xx,
    yy + other.yy,
    zz + other.zz,
    xy + other.xy,
    xz + other.xz,
    yz + other.yz,
  );

  MPSpaceVector operator *(MPSpaceVector vector) => MPSpaceVector(
    (xx * vector.x) + (xy * vector.y) + (xz * vector.z),
    (xy * vector.x) + (yy * vector.y) + (yz * vector.z),
    (xz * vector.x) + (yz * vector.y) + (zz * vector.z),
  );

  /// Only for the ones that have an inverse, as the ones here do: they are
  /// sums that include one of the same value in every direction.
  MPSymmetricMatrix get inverse {
    final double a = (yy * zz) - (yz * yz);
    final double b = (xz * yz) - (xy * zz);
    final double c = (xy * yz) - (xz * yy);
    final double determinant = (xx * a) + (xy * b) + (xz * c);

    return MPSymmetricMatrix(
      a / determinant,
      ((xx * zz) - (xz * xz)) / determinant,
      ((xx * yy) - (xy * xy)) / determinant,
      b / determinant,
      c / determinant,
      ((xy * xz) - (xx * yz)) / determinant,
    );
  }
}
