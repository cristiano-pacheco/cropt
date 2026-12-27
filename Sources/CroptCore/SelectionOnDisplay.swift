/// What the user chose to capture. Every Capture Mode needs to know the display it is on.
protocol SelectionOnDisplay {
  var display: Display { get }
}

extension AreaSelection: SelectionOnDisplay {}
extension WindowSelection: SelectionOnDisplay {}
