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

    /// Four clips in export-wudhu.mjs. Mirror only the paired limbs, regardless of UI language.
    var clip: Int {
        switch self {
        case .face: 0
        case .rightArm, .leftArm: 1
        case .head: 2
        case .rightFoot, .leftFoot: 3
        }
    }
}

struct WudhuGuideView: View {
    @State private var index = 0
    private static let artwork = Bundle.main.url(forResource: "Wudhu", withExtension: "pdf")
        .flatMap { CGPDFDocument($0 as CFURL) }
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
                    GuideLoop(duration: 2, stillTime: 1) { time in
                        let frame = Int((time * 24).rounded())
                        if let page = Self.artwork?.page(at: step.clip * 49 + frame + 1) {
                            GuideFrame(page: page)
                                .scaleEffect(x: step == .leftArm || step == .leftFoot ? -1 : 1, y: 1)
                        }
                    }
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxHeight: 340)
                    .frame(maxWidth: .infinity)
                    .background(Color(red: 0.98, green: 0.97, blue: 0.93), in: RoundedRectangle(cornerRadius: 24))
                    .accessibilityHidden(true)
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
            Link("According to Ayatollah Sistani", destination: URL(string: "https://www.sistani.org/english/book/26890/8479/")!)
        }
    }
}
