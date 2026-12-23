import SwiftUI

enum WudhuStep: Int, CaseIterable {
    case face, rightArm, leftArm, head, rightFoot, leftFoot

    var title: LocalizedStringKey {
        switch self {
        case .face: "Wash the face"
        case .rightArm: "Wash the right arm"
        case .leftArm: "Wash the left arm"
        case .head: "Wipe the head"
        case .rightFoot: "Wipe the right foot"
        case .leftFoot: "Wipe the left foot"
        }
    }

    var instruction: LocalizedStringKey {
        switch self {
        case .face:
            "Wash from the hairline to the bottom of the chin, covering the width between the tips of your thumb and middle finger. As an obligatory precaution, wash from top to bottom."
        case .rightArm, .leftArm:
            "Wash the entire arm from the elbow down to the fingertips, including the elbow and both sides of the hand."
        case .head:
            "Wipe a small area in the front quarter of your head, just above the forehead. Use the moisture left on your hand from wudhu. Do not take fresh water."
        case .rightFoot, .leftFoot:
            "Wipe the top of the foot from the tip of a toe to the raised part of the foot. As an obligatory precaution, continue to the ankle joint. Use only the moisture left on your hand."
        }
    }

    var note: LocalizedStringKey {
        switch self {
        case .face, .rightArm, .leftArm:
            "One wash is required. A second is recommended. A third is forbidden."
        case .head:
            "Preferably use your right palm and wipe an area one finger long and three fingers wide. The surface must be dry enough for moisture to transfer."
        case .rightFoot:
            "Preferably use your right hand. As an obligatory precaution, do not wipe the left foot before the right. The foot must be dry enough for moisture to transfer."
        case .leftFoot:
            "Preferably use your left hand. The foot must be dry enough for moisture to transfer."
        }
    }

    var artwork: ImageResource {
        switch self {
        case .face: .wudhuFace
        case .rightArm, .leftArm: .wudhuArm
        case .head: .wudhuHead
        case .rightFoot, .leftFoot: .wudhuFoot
        }
    }

    var mirrored: Bool {
        self == .leftArm || self == .leftFoot
    }

    /// Traced on the 1024 pt masters. SwiftUI Path uses postfix drawing commands.
    var coverage: Path? {
        switch self {
        case .face:
            Path("""
            391 305 m 413 251 467 210 496 193 c 502 230 532 241 548 252 c
            556 320 596 325 541 405 c 510 453 455 467 430 407 c
            407 370 395 353 391 305 c h
            """)
        case .rightArm, .leftArm:
            Path("""
            227 598 m 228 555 261 533 307 533 c 318 554 l
            271 580 246 603 266 619 c 280 644 332 633 376 626 c
            446 690 488 714 549 752 c 593 791 639 800 657 832 c
            678 844 702 922 700 933 c 696 943 688 938 683 928 c
            697 961 678 972 667 950 c 666 967 650 966 645 947 c
            629 914 l 645 950 619 963 611 931 c 576 878 533 878 517 815 c
            494 786 373 764 306 706 c 242 651 226 668 227 598 c h
            """)
        case .head:
            nil
        case .rightFoot, .leftFoot:
            Path("""
            376 775 m 381 710 368 615 366 508 c 351 420 382 366 380 301 c
            383 219 451 208 469 260 c 483 240 519 238 525 281 c
            549 255 573 275 571 312 c 595 294 610 319 606 360 c
            628 343 646 381 635 421 c 648 540 612 672 570 775 c
            510 795 430 795 376 775 c h
            """)
        }
    }

    /// Coordinates in the square artwork, before mirroring.
    var stroke: (start: CGPoint, end: CGPoint) {
        switch self {
        case .face: (CGPoint(x: 622, y: 200), CGPoint(x: 622, y: 446))
        case .rightArm, .leftArm: (CGPoint(x: 181, y: 665), CGPoint(x: 556, y: 962))
        case .head: (CGPoint(x: 492, y: 107), CGPoint(x: 424, y: 218))
        case .rightFoot, .leftFoot: (CGPoint(x: 320, y: 229), CGPoint(x: 320, y: 790))
        }
    }
}

private struct WudhuIllustration: View {
    let step: WudhuStep
    private let teal = Color(red: 0.02, green: 0.4, blue: 0.42)

    var body: some View {
        let area = step.coverage
        Image(step.artwork)
            .resizable()
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                GuideLoop(duration: 2, stillTime: 2) { time in
                    Canvas { context, size in
                        let scale = size.width / 1024
                        context.scaleBy(x: scale, y: scale)
                        let progress = (1 - cos(.pi * time / 2)) / 2

                        if let area {
                            let bounds = area.boundingRect
                            var wash = context
                            wash.clip(to: Path(CGRect(x: 0, y: 0, width: 1024,
                                                      height: bounds.minY + bounds.height * progress)))
                            wash.fill(area, with: .color(Color(red: 0.12, green: 0.75, blue: 0.79).opacity(0.34)))
                            wash.stroke(area, with: .color(teal.opacity(0.8)), lineWidth: 5)

                            if step == .rightArm || step == .leftArm {
                                drawArmRing(in: context, progress: progress)
                            }
                        }

                        drawArrow(in: context, progress: progress)
                    }
                }
                .id(step)
            }
            .environment(\.layoutDirection, .leftToRight)
            .scaleEffect(x: step.mirrored ? -1 : 1, y: 1)
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .accessibilityHidden(true)
    }

    /// A dashed far edge shows that the wash continues behind the arm.
    private func drawArmRing(in context: GraphicsContext, progress: Double) {
        var ring = context
        ring.opacity = min(1, max(0, (progress - 0.38) * 6))
        ring.translateBy(x: 417, y: 714)
        ring.rotate(by: .degrees(34))
        ring.scaleBy(x: 0.46, y: 1)
        for back in [true, false] {
            var arc = Path()
            arc.addArc(center: .zero, radius: 83, startAngle: .degrees(-90),
                       endAngle: .degrees(90), clockwise: back)
            ring.stroke(arc, with: .color(.white), lineWidth: 19)
            ring.stroke(arc, with: .color(teal),
                        style: StrokeStyle(lineWidth: 12, dash: back ? [19, 11] : []))
        }
    }

    private func drawArrow(in context: GraphicsContext, progress: Double) {
        var context = context
        let (start, end) = step.stroke
        let dx = end.x - start.x
        let dy = end.y - start.y
        context.translateBy(x: start.x, y: start.y)
        context.rotate(by: .radians(atan2(dy, dx)))
        let length = hypot(dx, dy)
        let tip = 48 + (length - 48) * progress
        var arrow = Path()
        arrow.move(to: .zero)
        arrow.addLine(to: CGPoint(x: tip, y: 0))
        arrow.move(to: CGPoint(x: tip - 28, y: -24))
        arrow.addLine(to: CGPoint(x: tip, y: 0))
        arrow.addLine(to: CGPoint(x: tip - 28, y: 24))
        context.stroke(arrow, with: .color(.white.opacity(0.9)),
                       style: StrokeStyle(lineWidth: 24, lineCap: .round, lineJoin: .round))
        context.stroke(arrow, with: .color(teal),
                       style: StrokeStyle(lineWidth: 13, lineCap: .round, lineJoin: .round))
    }
}

struct WudhuGuideView: View {
    @State private var index = 0

    var body: some View {
        GuidePager(count: WudhuStep.allCases.count + 1, selection: $index) { page in
            instructions(page)
        }
        .navigationTitle("Wudhu")
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func instructions(_ index: Int) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let step = WudhuStep(rawValue: index - 1) {
                    Text("Step \(index) of \(WudhuStep.allCases.count)").foregroundStyle(.secondary)
                    Text(step.title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                    WudhuIllustration(step: step)
                        .frame(maxHeight: 340)
                        .frame(maxWidth: .infinity)
                    Text(step.instruction)
                    Text(step.note).foregroundStyle(.secondary)
                } else {
                    preparation
                }
            }
            .frame(maxWidth: 560, alignment: .leading)
            .padding()
        }
    }

    private var preparation: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Before you begin").font(.title.bold())
            Text("Use pure, unmixed water that you have permission to use.")
            Text("The parts you wash or wipe must be ritually pure. When washing with abundant (kurr) water, they may become pure during the wash.")
            Text("Remove anything that blocks water from reaching the skin, such as paint, nail polish or a thick layer of cream.")
            Text("Follow the steps in order without long breaks. If you pause briefly, make sure the parts already washed are still damp.")
            Text("Intention").font(.title2.bold())
            Text("Intend to perform wudhu for the sake of Allah, seeking closeness to Him.")
        }
    }
}
