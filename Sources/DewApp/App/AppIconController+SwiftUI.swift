import AppKit
import DewCore
import SwiftUI

/// The Dew mark (`DewMark`) of Dew's own icon, `size` points across: its sun and glass wave without the tile, in the
/// Light or Dark look of the surface it's on.
struct DewMarkImage: View {
  var size: CGFloat

  var body: some View {
    // The mark's picture by name (`DewImage.markName`), drawn from DewCore's bundle.
    Group {
      if let image = DewImage.nsImage(named: DewImage.markName("dew", points: size)) {
        Image(nsImage: image)
          .resizable()
          .interpolation(.high)
          .aspectRatio(1, contentMode: .fit)
      }
    }
    .frame(width: size, height: size)
  }
}
