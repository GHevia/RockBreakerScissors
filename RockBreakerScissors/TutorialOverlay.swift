//
//  TutorialOverlay.swift
//  RockBreakerScissors
//
//  Created by Grant Hevia on 4/28/26.
//

import Foundation
import SwiftUI

struct TutorialOverlay: View {
    let title: String
    let message: String
    let isLastStep: Bool
    let onNext: () -> Void
    let onSkip: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.caption.bold())
                .textCase(.uppercase)
                .foregroundColor(.white.opacity(0.72))

            Text(message)
                .font(.subheadline.bold())
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Button(isLastStep ? "Play" : "Next", action: onNext)
                    .font(.headline.bold())
                    .buttonStyle(TutorialButtonStyle())

                Spacer()

                Button("Skip") {
                    onSkip()
                }
                .font(.headline.bold())
                .buttonStyle(TutorialButtonStyle())
            }
        }
        .padding(14)
        .frame(maxWidth: 320, alignment: .leading)
        .background(Color.black.opacity(0.78))
        .foregroundColor(.white)
        .cornerRadius(14)
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }
}

private struct TutorialButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(Color.white.opacity(configuration.isPressed ? 0.25 : 0.08))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.85), lineWidth: 1.5))
            .cornerRadius(10)
    }
}
