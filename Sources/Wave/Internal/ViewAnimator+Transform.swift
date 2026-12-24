//
//  ViewAnimator+Transform.swift
//  Wave
//

#if os(iOS)
import UIKit

extension ViewAnimator {
    struct AffineComponents {
        var scale: CGPoint
        var rotation: CGFloat = 0
        private var skew: CGFloat = 0
        private var collapsedProjection: CGFloat = 0

        init(_ matrix: CGAffineTransform) {
            let (a, b, c, d) = (matrix.a, matrix.b, matrix.c, matrix.d)
            scale = CGPoint(x: a, y: d)
            if b == 0, c == 0, a >= 0, d >= 0 { return }

            let x = hypot(a, b)
            let y = hypot(c, d)
            guard x > 0 else {
                // Only the y axis can still tell us the angle.
                scale.y = y
                if y > 0 { rotation = atan2(-c, d) }
                return
            }

            // Resolve the second axis into components along and perpendicular
            // to the first. A reflection has one negative scale. Choose the
            // shorter rotation so either axis can be mirrored without a turn.
            let reflected = a * d < b * c
            scale.x = reflected && a < 0 ? -x : x
            let cosAngle = a / scale.x
            let sinAngle = b / scale.x
            let height = cosAngle * d - sinAngle * c
            rotation = atan2(sinAngle, cosAngle)
            let projection = cosAngle * c + sinAngle * d
            let tolerance = 8 * CGFloat.ulpOfOne * y
            if abs(height) <= tolerance {
                // Parallel axes have no finite skew factor. Preserve the
                // projection itself so rotation can still turn both axes.
                scale.y = 0
                collapsedProjection = projection
            } else {
                scale.y = height
                if abs(projection) > tolerance { skew = projection / height }
            }
        }

        func transform(tx: CGFloat, ty: CGFloat) -> CGAffineTransform {
            // A local point is scaled, skewed, rotated, then translated.
            let shear = skew * scale.y + collapsedProjection
            var result = CGAffineTransform(a: scale.x, b: 0, c: shear, d: scale.y, tx: 0, ty: 0)
            if rotation != 0 {
                result = result.concatenating(CGAffineTransform(rotationAngle: rotation))
            }
            result.tx = tx
            result.ty = ty
            return result
        }
    }

    func components(of matrix: CGAffineTransform) -> AffineComponents {
        // The matrix loses full turns and, at zero scale, the entire angle.
        // Reuse our values until the caller replaces the linear part of the transform.
        if let last = lastTransform, last.matrix.a == matrix.a, last.matrix.b == matrix.b,
           last.matrix.c == matrix.c, last.matrix.d == matrix.d {
            return last.components
        }
        lastTransform = nil
        return AffineComponents(matrix)
    }

    func updateTransform(_ update: (inout AffineComponents) -> Void) {
        // Compose with the other springs' displayed values, never their targets.
        let matrix = view.transform
        var current = components(of: matrix)
        update(&current)
        let result = current.transform(tx: matrix.tx, ty: matrix.ty)
        lastTransform = (result, current)
        view.transform = result
    }
}
#endif
