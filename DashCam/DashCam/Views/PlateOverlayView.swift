import SwiftUI

struct PlateOverlayView: View {
    let detectedPlates: [DetectedPlateInfo]

    var body: some View {
        GeometryReader { geometry in
            ForEach(Array(detectedPlates.enumerated()), id: \.offset) { index, plate in
                PlateBoxView(plate: plate, containerSize: geometry.size)
            }
        }
    }
}

struct PlateBoxView: View {
    let plate: DetectedPlateInfo
    let containerSize: CGSize

    var body: some View {
        let frame = convertBoundingBox(plate.boundingBox, in: containerSize)

        ZStack(alignment: .topLeading) {
            // Bounding box
            Rectangle()
                .stroke(Color.green, lineWidth: 2)
                .background(Color.green.opacity(0.1))
                .frame(width: frame.width, height: frame.height)

            // Plate number label
            Text(plate.plateNumber)
                .font(.system(.caption, design: .monospaced))
                .fontWeight(.bold)
                .foregroundColor(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.green)
                .cornerRadius(4)
                .offset(y: -24)
        }
        .position(x: frame.midX, y: frame.midY)
        .animation(.easeInOut(duration: 0.2), value: frame)
    }

    private func convertBoundingBox(_ boundingBox: CGRect, in size: CGSize) -> CGRect {
        // Vision coordinates: origin at bottom-left, normalized 0-1
        // Convert to UIKit coordinates: origin at top-left
        let x = boundingBox.origin.x * size.width
        let y = (1 - boundingBox.origin.y - boundingBox.height) * size.height
        let width = boundingBox.width * size.width
        let height = boundingBox.height * size.height

        return CGRect(x: x, y: y, width: width, height: height)
    }
}

struct PlateDetectionIndicator: View {
    @Binding var isDetecting: Bool
    let platesCount: Int

    var body: some View {
        HStack(spacing: 8) {
            // Scanning indicator
            if isDetecting {
                ScanningAnimation()
            }

            // Count badge
            if platesCount > 0 {
                HStack(spacing: 4) {
                    Image(systemName: "rectangle.inset.filled")
                        .foregroundColor(.green)
                    Text("\(platesCount)")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.black.opacity(0.6))
                .cornerRadius(6)
            }
        }
    }
}

struct ScanningAnimation: View {
    @State private var isAnimating = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<3) { index in
                Rectangle()
                    .fill(Color.green)
                    .frame(width: 3, height: isAnimating ? 16 : 8)
                    .animation(
                        Animation.easeInOut(duration: 0.4)
                            .repeatForever()
                            .delay(Double(index) * 0.1),
                        value: isAnimating
                    )
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(Color.black.opacity(0.6))
        .cornerRadius(4)
        .onAppear {
            isAnimating = true
        }
    }
}

struct PlateToast: View {
    let plate: DetectedPlate
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                // Plate icon
                Image(systemName: "rectangle.inset.filled")
                    .font(.title2)
                    .foregroundColor(.green)

                VStack(alignment: .leading, spacing: 2) {
                    Text("License Plate Detected")
                        .font(.caption)
                        .foregroundColor(.gray)

                    Text(plate.plateNumber)
                        .font(.system(.headline, design: .monospaced))
                        .foregroundColor(.white)
                }

                Spacer()

                // Status indicator
                if plate.isLookingUp {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .scaleEffect(0.8)
                } else if let result = plate.lookupResult {
                    Circle()
                        .fill(result.statusColor)
                        .frame(width: 12, height: 12)
                }

                Image(systemName: "chevron.right")
                    .foregroundColor(.gray)
            }
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.black.opacity(0.9))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.green.opacity(0.5), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(PlainButtonStyle())
    }
}

#Preview {
    ZStack {
        Color.gray

        PlateOverlayView(detectedPlates: [
            DetectedPlateInfo(
                plateNumber: "ABC1234",
                boundingBox: CGRect(x: 0.3, y: 0.4, width: 0.2, height: 0.1),
                confidence: 0.95,
                image: nil
            )
        ])
    }
}
