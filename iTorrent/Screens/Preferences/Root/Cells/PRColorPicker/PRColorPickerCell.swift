//
//  PRColorPickerCell.swift
//  ReManga
//
//  Created by Даниил Виноградов on 01.06.2023.
//

import MvvmFoundation
import UIKit

class PRColorPickerCell<VM: PRColorPickerViewModel>: MvvmCollectionViewListCell<VM> {
    @IBOutlet private var colorsStack: UIStackView!
    @IBOutlet private var scrollView: UIScrollView!
    private let colors: [UIColor] = [
        .accent,
        .systemBlue,
        .systemIndigo,
        .systemPurple,
        .systemPink,
        .systemRed,
        .systemOrange,
        .systemYellow,
        .systemGreen,
        .systemMint,
        .systemTeal,
        .systemCyan
    ]
    private let colorViewSize: Double = 38
    private lazy var delegates = Delegates(parent: self)

    override func initSetup() {
        fillWithColors()
    }

    override func layoutMarginsDidChange() {
        super.layoutMarginsDidChange()
        scrollView.contentInset.left = layoutMargins.left
        scrollView.contentInset.right = layoutMargins.right
    }

    @IBAction func colorPicker(_ sender: UIControl) {
        let vc = CustomColorPickerViewController()
        vc.selectedColor = PreferencesStorage.shared.tintColor
        vc.delegate = delegates
        viewController?.present(vc, animated: true)
    }
}

private extension PRColorPickerCell {
    func fillWithColors() {
        for color in colors {
            let view = makeColorView(color)
            view.addAction(.init { _ in
                PreferencesStorage.shared.tintColor = color
                // The icon's card takes the same color.
                AccentIcon.apply(for: color)
            }, for: .touchUpInside)
            colorsStack.addArrangedSubview(view)
        }

        for view in colorsStack.arrangedSubviews {
            view.layer.cornerRadius = colorViewSize / 2
            view.layer.borderWidth = 1
            view.borderColor = .label
        }
    }

    func makeColorView(_ color: UIColor) -> UIControl {
        let view = UIControl()

        view.translatesAutoresizingMaskIntoConstraints = false
        view.backgroundColor = color

        NSLayoutConstraint.activate([
            view.widthAnchor.constraint(equalToConstant: colorViewSize),
            view.heightAnchor.constraint(equalToConstant: colorViewSize)
        ])

        return view
    }
}

extension PRColorPickerCell {
    class Delegates: DelegateObject<PRColorPickerCell>, UIColorPickerViewControllerDelegate {
        func colorPickerViewController(_ viewController: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
            PreferencesStorage.shared.tintColor = color
            // A custom color has no icon of its own: the main icon (once the color is chosen).
            if !continuously { AccentIcon.apply(for: color) }
        }
    }
}

private class CustomColorPickerViewController: UIColorPickerViewController {
    override func viewDidLoad() {
        super.viewDidLoad()

        if #available(iOS 26.0, visionOS 26, *) {
            maximumLinearExposure = 2
        }

#if !os(visionOS)
        // Custom detents started to be supported for remote view controllers yet from iOS 17
        if #available(iOS 17, *) {
            guard let sheet = sheetPresentationController else { return }
            sheet.prefersGrabberVisible = true

            sheet.detents = [.custom(resolver: { [unowned self] context in
                let height = preferredContentSize.height
                return min(height, context.maximumDetentValue)
            })]

            publisher(for: \.preferredContentSize).sink(receiveValue: { _ in
                sheet.animateChanges {
                    sheet.invalidateDetents()
                }
            }).store(in: disposeBag)
        }
#endif
    }

    private var disposeBag = DisposeBag()
}
