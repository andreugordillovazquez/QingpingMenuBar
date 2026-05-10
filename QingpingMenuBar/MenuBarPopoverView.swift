// MenuBarPopoverView.swift
// The main popover UI shown when the user clicks the menu bar icon.
// Contains the header (device name, battery, staleness), sensor rows with sparklines,
// expandable Swift Charts detail views, settings panel, and footer controls.
// Also defines supporting types: SensorRow, ExpandedChartView, SparklineView,
// Trend, MenuBarMetric, TemperatureUnit, and their UserDefaults-backed settings.

import SwiftUI
import ServiceManagement
import Charts

struct MenuBarPopoverView: View {
    var viewModel: AirQualityViewModel
    @State private var showSettings: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {

            header
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 12)

            if let error = viewModel.errorMessage {
                errorBanner(error)
                    .padding(16)
            }

            if viewModel.reading != .placeholder || viewModel.errorMessage == nil {
                sensorList
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
            }

            if showSettings {
                settingsSection
                    .padding(16)
            }

            footer
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
        }
        .frame(width: 320)
        .background(.regularMaterial)
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(viewModel.deviceName)
                        .font(.headline)
                    if let battery = viewModel.reading.battery {
                        HStack(spacing: 2) {
                            Image(systemName: batteryIcon(battery))
                                .font(.caption2)
                            Text("\(Int(battery))%")
                                .font(.caption)
                        }
                        .foregroundStyle(.secondary)
                    }
                }
                if viewModel.isDeviceOffline {
                    HStack(spacing: 4) {
                        Image(systemName: "wifi.slash")
                            .font(.caption2)
                        Text("Device offline")
                            .font(.caption)
                    }
                    .foregroundStyle(.red)
                } else if viewModel.reading != .placeholder {
                    HStack(spacing: 4) {
                        if viewModel.isStale {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(.yellow)
                        }
                        Text("\(viewModel.reading.timestamp, style: .relative) ago")
                            .font(.caption)
                            .foregroundStyle(viewModel.isStale ? .yellow : .secondary)
                    }
                }
            }
            Spacer()
            overallBadge
        }
    }

    private var overallBadge: some View {
        let level = AirQualityThresholds.overallLevel(reading: viewModel.reading)
        return HStack(spacing: 4) {
            Image(systemName: level.systemImage)
            Text(level.rawValue)
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(level.color)
    }

    // MARK: - Sensor List with Sparklines

    /// Renders sensor rows in the user-defined order. Rows whose data is nil are skipped.
    private var sensorList: some View {
        VStack(spacing: 6) {
            ForEach(viewModel.sensorOrder) { sensor in
                sensorRow(for: sensor)
            }
        }
    }

    @ViewBuilder
    private func sensorRow(for sensor: SensorType) -> some View {
        let r = viewModel.reading
        switch sensor {
        case .co2:
            if let v = r.co2 {
                SensorRow(title: "CO₂", icon: "carbon.dioxide.cloud",
                    value: "\(Int(v))", unit: "ppm",
                    level: AirQualityThresholds.co2Level(v),
                    history: viewModel.co2History,
                    thresholdColor: { AirQualityThresholds.co2Level($0).color })
            }
        case .pm25:
            if let v = r.pm25 {
                SensorRow(title: "PM2.5", icon: "aqi.medium",
                    value: String(format: "%.0f", v), unit: "µg/m³",
                    level: AirQualityThresholds.pm25Level(v),
                    history: viewModel.pm25History,
                    thresholdColor: { AirQualityThresholds.pm25Level($0).color })
            }
        case .pm10:
            if let v = r.pm10 {
                SensorRow(title: "PM10", icon: "aqi.low",
                    value: String(format: "%.0f", v), unit: "µg/m³",
                    level: AirQualityThresholds.pm10Level(v),
                    history: viewModel.pm10History,
                    thresholdColor: { AirQualityThresholds.pm10Level($0).color })
            }
        case .temperature:
            if let v = r.temperature {
                let unit = viewModel.temperatureUnit
                SensorRow(title: "Temp", icon: "thermometer.medium",
                    value: String(format: "%.1f", unit.convert(v)), unit: unit.symbol,
                    level: AirQualityThresholds.temperatureLevel(v),
                    history: viewModel.tempHistory,
                    thresholdColor: { AirQualityThresholds.temperatureLevel($0).color })
            }
        case .humidity:
            if let v = r.humidity {
                SensorRow(title: "Humidity", icon: "humidity",
                    value: String(format: "%.0f", v), unit: "%",
                    level: AirQualityThresholds.humidityLevel(v),
                    history: viewModel.humidityHistory,
                    thresholdColor: { AirQualityThresholds.humidityLevel($0).color })
            }
        case .tvocIndex:
            if let v = r.tvocIndex {
                let tvocUnit = viewModel.tvocUnit
                SensorRow(title: "TVOC", icon: "wind",
                    value: tvocUnit.format(v), unit: tvocUnit.unitSuffix,
                    level: AirQualityThresholds.tvocIndexLevel(v),
                    history: viewModel.tvocHistory,
                    thresholdColor: { AirQualityThresholds.tvocIndexLevel($0).color })
            }
        case .noise:
            if let v = r.noise {
                SensorRow(title: "Noise", icon: "waveform",
                    value: String(format: "%.0f", v), unit: "dB",
                    level: AirQualityThresholds.noiseLevel(v),
                    history: viewModel.noiseHistory,
                    thresholdColor: { AirQualityThresholds.noiseLevel($0).color })
            }
        }
    }

    /// Visual offset applied to each sensor-order row during a drag.
    /// The dragged item floats with the pointer; items in between shift to show the landing zone.
    private func sensorRowOffset(for index: Int, rowHeight: CGFloat) -> CGFloat {
        guard let from = dragIndex else { return 0 }
        if index == from { return dragOffset }
        let steps = Int((dragOffset / rowHeight).rounded())
        let to = max(0, min(viewModel.sensorOrder.count - 1, from + steps))
        if from < to && index > from && index <= to { return -rowHeight }
        if from > to && index < from && index >= to { return rowHeight }
        return 0
    }

    private func batteryIcon(_ percent: Double) -> String {
        switch percent {
        case ..<25:  return "battery.25percent"
        case ..<50:  return "battery.50percent"
        case ..<75:  return "battery.75percent"
        default:     return "battery.100percent"
        }
    }

    // MARK: - Settings Section

    @State private var appKey: String = CredentialsStore.appKey ?? ""
    @State private var appSecret: String = CredentialsStore.appSecret ?? ""
    @State private var saved: Bool = false
    @State private var launchAtLogin: Bool = SMAppService.mainApp.status == .enabled
    @State private var editingCredentials: Bool = false
    @State private var selectedMetric: MenuBarMetric = MenuBarMetric.from(stored: MenuBarMetricSetting.metric)
    @State private var selectedTempUnit: TemperatureUnit = .current
    @State private var selectedDataSource: DataSource = DataSource.from(stored: DataSourceSetting.source)
    @State private var selectedTVOCUnit: TVOCUnit = TVOCUnit.current
    @State private var dragIndex: Int? = nil
    @State private var dragOffset: CGFloat = 0

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Data source
            HStack {
                Text("Data Source")
                    .font(.caption)
                Spacer()
                Picker("Data Source", selection: $selectedDataSource) {
                    ForEach(DataSource.allCases) { source in
                        Text(source.label).tag(source)
                    }
                }
                .labelsHidden()
                .font(.caption)
            }
            .onChange(of: selectedDataSource) { _, newValue in
                viewModel.dataSource = newValue
            }

            // Credentials (only shown in Cloud API mode)
            if selectedDataSource == .cloudAPI, CredentialsStore.hasCredentials && !editingCredentials {
                HStack {
                    Label("API connected", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                    Spacer()
                    Button("Edit") {
                        editingCredentials = true
                    }
                    .font(.caption)
                    .buttonStyle(.borderless)
                }
            } else if selectedDataSource == .cloudAPI {
                VStack(alignment: .leading, spacing: 6) {
                    Text("API Credentials")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    TextField("App Key", text: $appKey)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                    SecureField("App Secret", text: $appSecret)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                    HStack {
                        Button("Save") {
                            CredentialsStore.appKey = appKey.trimmingCharacters(in: .whitespacesAndNewlines)
                            CredentialsStore.appSecret = appSecret.trimmingCharacters(in: .whitespacesAndNewlines)
                            editingCredentials = false
                            saved = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { saved = false }
                        }
                        .font(.caption)
                        .disabled(appKey.isEmpty || appSecret.isEmpty)

                        if CredentialsStore.hasCredentials {
                            Button("Cancel") {
                                appKey = CredentialsStore.appKey ?? ""
                                appSecret = CredentialsStore.appSecret ?? ""
                                editingCredentials = false
                            }
                            .font(.caption)
                            .buttonStyle(.borderless)
                        }

                        if saved {
                            Label("Saved", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                                .font(.caption)
                        }
                    }
                }
            }

            // Menu bar metric
            HStack {
                Text("Menu Bar Metric")
                    .font(.caption)
                Spacer()
                Picker("Menu Bar Metric", selection: $selectedMetric) {
                    ForEach(MenuBarMetric.allCases) { metric in
                        Text(metric.label(unit: viewModel.temperatureUnit, tvocUnit: viewModel.tvocUnit)).tag(metric)
                    }
                }
                .labelsHidden()
                .font(.caption)
            }
            .onChange(of: selectedMetric) { _, newValue in
                MenuBarMetricSetting.metric = newValue.rawValue
                viewModel.menuBarMetric = newValue
            }

            // Temperature unit
            HStack {
                Text("Temperature")
                    .font(.caption)
                Spacer()
                Picker("Temperature", selection: $selectedTempUnit) {
                    ForEach(TemperatureUnit.allCases) { unit in
                        Text(unit.label).tag(unit)
                    }
                }
                .labelsHidden()
                .font(.caption)
            }
            .onChange(of: selectedTempUnit) { _, newValue in
                TemperatureUnitSetting.unit = newValue.rawValue
                viewModel.temperatureUnit = newValue
            }

            // eTVOC unit
            HStack {
                Text("eTVOC Unit")
                    .font(.caption)
                Spacer()
                Picker("eTVOC Unit", selection: $selectedTVOCUnit) {
                    ForEach(TVOCUnit.allCases) { unit in
                        Text(unit.label).tag(unit)
                    }
                }
                .labelsHidden()
                .font(.caption)
            }
            .onChange(of: selectedTVOCUnit) { _, newValue in
                TVOCUnitSetting.unit = newValue.rawValue
                viewModel.tvocUnit = newValue
            }

            // Sensor order — drag to reorder
            VStack(alignment: .leading, spacing: 4) {
                Text("Sensor Order")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                let rowHeight: CGFloat = 26
                VStack(spacing: 3) {
                    ForEach(Array(viewModel.sensorOrder.enumerated()), id: \.element) { index, sensor in
                        HStack(spacing: 6) {
                            Image(systemName: sensor.icon)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .frame(width: 14)
                            Text(sensor.displayName)
                                .font(.caption)
                            Spacer()
                            Image(systemName: "line.3.horizontal")
                                .font(.system(size: 9))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 4)
                        .padding(.horizontal, 8)
                        .background(
                            dragIndex == index
                                ? AnyShapeStyle(Color.accentColor.opacity(0.15))
                                : AnyShapeStyle(.fill.quaternary),
                            in: RoundedRectangle(cornerRadius: 4)
                        )
                        .offset(y: sensorRowOffset(for: index, rowHeight: rowHeight))
                        .zIndex(dragIndex == index ? 1 : 0)
                        .animation(.easeInOut(duration: 0.15), value: dragIndex)
                        .gesture(
                            DragGesture()
                                .onChanged { value in
                                    if dragIndex == nil { dragIndex = index }
                                    dragOffset = value.translation.height
                                }
                                .onEnded { value in
                                    guard let from = dragIndex else { return }
                                    let steps = Int((value.translation.height / rowHeight).rounded())
                                    let to = max(0, min(viewModel.sensorOrder.count - 1, from + steps))
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        if to != from {
                                            viewModel.sensorOrder.move(
                                                fromOffsets: IndexSet(integer: from),
                                                toOffset: to > from ? to + 1 : to
                                            )
                                            SensorOrderSetting.order = viewModel.sensorOrder
                                        }
                                    }
                                    dragIndex = nil
                                    dragOffset = 0
                                }
                        )
                    }
                }
                Text("Drag rows to reorder")
                    .font(.system(size: 9))
                    .foregroundStyle(.tertiary)
            }

            // Launch at login
            HStack {
                Text("Launch at login")
                    .font(.caption)
                Spacer()
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }
                .onChange(of: launchAtLogin) { _, newValue in
                    do {
                        if newValue {
                            try SMAppService.mainApp.register()
                        } else {
                            try SMAppService.mainApp.unregister()
                        }
                    } catch {
                        // Launch at login toggle failed — revert UI
                        launchAtLogin = SMAppService.mainApp.status == .enabled
                    }
                }
        }
    }

    // MARK: - Error Banner

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            if viewModel.dataSource == .cloudAPI {
                Button {
                    Task { await viewModel.refresh() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .disabled(viewModel.isLoading)
            } else {
                // BLE mode indicator
                HStack(spacing: 4) {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.caption2)
                    Text("Live")
                        .font(.caption)
                }
                .foregroundStyle(.green)
            }

            Spacer()

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showSettings.toggle()
                }
            } label: {
                Label("Settings", systemImage: "gearshape")
                    .font(.caption)
            }
            .buttonStyle(.borderless)

            Spacer()
                .frame(width: 12)

            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                Label("Quit", systemImage: "power")
                    .font(.caption)
            }
            .buttonStyle(.borderless)
        }
    }
}

// MARK: - Sensor Row with Sparkline

/// A single metric row showing title, value, trend arrow, and a sparkline.
/// Tapping expands it to show an interactive Swift Charts detail view.
struct SensorRow: View {
    let title: String
    let icon: String
    let value: String
    let unit: String
    let level: QualityLevel
    let history: [HistoryPoint]
    let thresholdColor: (Double) -> Color

    @State private var expanded = false

    private var trend: Trend {
        Trend.from(history: history)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Image(systemName: icon)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(title)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(value)
                            .font(.title3.monospacedDigit().weight(.semibold))
                            .foregroundStyle(level.color)
                        Text(unit)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                        if trend != .stable {
                            Image(systemName: trend.systemImage)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(trend.color(for: level))
                        }
                    }
                }
                .frame(maxWidth: expanded ? .infinity : 110, alignment: .leading)

                if !expanded, history.count >= 2 {
                    SparklineView(points: history, thresholdColor: thresholdColor)
                        .frame(height: 32)
                        .frame(maxWidth: .infinity)
                } else if !expanded {
                    Spacer()
                }
            }

            if expanded && history.count >= 2 {
                ExpandedChartView(points: history, unit: unit, thresholdColor: thresholdColor)
                    .frame(height: 120)
                    .padding(.top, 8)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.2)) {
                expanded.toggle()
            }
        }
    }
}

// MARK: - Expanded Chart View

/// Interactive 24h chart using Swift Charts. Shows threshold-colored line segments
/// with Catmull-Rom interpolation and a hover cursor with tooltip annotation.
struct ExpandedChartView: View {
    let points: [HistoryPoint]
    let unit: String
    let thresholdColor: (Double) -> Color

    @State private var selectedPoint: HistoryPoint?

    private var yMin: Double {
        let values = points.map(\.value)
        let dataMin = values.min() ?? 0
        let dataMax = values.max() ?? 1
        let pad = max((dataMax - dataMin) * 0.1, 1)
        return max(0, dataMin - pad)
    }

    private var yMax: Double {
        let values = points.map(\.value)
        let dataMin = values.min() ?? 0
        let dataMax = values.max() ?? 1
        let pad = max((dataMax - dataMin) * 0.1, 1)
        return dataMax + pad
    }

    /// Splits points into runs of the same threshold color. Adjacent segments overlap
    /// by one point so the line appears continuous across color transitions.
    private var segments: [ChartSegment] {
        guard points.count >= 2 else { return [] }
        var result: [ChartSegment] = []
        var currentColor = thresholdColor(points[0].value)
        var currentPoints = [points[0]]

        for i in 1..<points.count {
            let color = thresholdColor(points[i].value)
            if color != currentColor {
                result.append(ChartSegment(color: currentColor, points: currentPoints))
                currentColor = color
                currentPoints = [points[i - 1]]
            }
            currentPoints.append(points[i])
        }
        result.append(ChartSegment(color: currentColor, points: currentPoints))
        return result
    }

    @ChartContentBuilder
    private var lineMarks: some ChartContent {
        ForEach(Array(segments.enumerated()), id: \.offset) { idx, segment in
            ForEach(segment.points) { point in
                LineMark(
                    x: .value("Time", point.timestamp),
                    y: .value("Value", point.value),
                    series: .value("Segment", idx)
                )
                .foregroundStyle(segment.color)
                .lineStyle(StrokeStyle(lineWidth: 1.5))
                .interpolationMethod(.catmullRom)
            }
        }
    }

    @ChartContentBuilder
    private var cursorMarks: some ChartContent {
        if let selected = selectedPoint {
            PointMark(
                x: .value("Time", selected.timestamp),
                y: .value("Value", selected.value)
            )
            .foregroundStyle(thresholdColor(selected.value))
            .symbolSize(30)
        }
    }

    private func annotationLabel(for point: HistoryPoint) -> some View {
        VStack(spacing: 2) {
            Text(point.timestamp, format: .dateTime.hour().minute().second())
                .foregroundStyle(.secondary)
            Text("\(formatValue(point.value)) \(unit)")
                .fontWeight(.semibold)
                .foregroundStyle(thresholdColor(point.value))
        }
        .font(.system(size: 9).monospacedDigit())
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 4))
    }

    var body: some View {
        Chart {
            lineMarks
            cursorMarks
        }
        .tint(.primary)
        .chartYScale(domain: yMin ... yMax)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { value in
                AxisValueLabel {
                    if let date = value.as(Date.self) {
                        Text(date, format: .dateTime.hour().minute())
                            .font(.system(size: 8))
                            .foregroundColor(.primary.opacity(0.5))
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { value in
                AxisValueLabel {
                    if let num = value.as(Double.self) {
                        Text(formatValue(num))
                            .font(.system(size: 8))
                            .foregroundColor(.primary.opacity(0.5))
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    Rectangle()
                        .fill(.clear)
                        .contentShape(Rectangle())
                        .onContinuousHover { phase in
                            switch phase {
                            case .active(let location):
                                guard let plotFrame = proxy.plotFrame else { return }
                                let origin = geo[plotFrame].origin
                                let x = location.x - origin.x
                                if let date: Date = proxy.value(atX: x) {
                                    selectedPoint = closestPoint(to: date)
                                }
                            case .ended:
                                selectedPoint = nil
                            }
                        }

                    if let selected = selectedPoint,
                       let plotFrame = proxy.plotFrame {
                        let frame = geo[plotFrame]
                        if let xPos: CGFloat = proxy.position(forX: selected.timestamp) {
                            // Dashed vertical line
                            Path { path in
                                path.move(to: CGPoint(x: frame.origin.x + xPos, y: frame.origin.y))
                                path.addLine(to: CGPoint(x: frame.origin.x + xPos, y: frame.origin.y + frame.height))
                            }
                            .stroke(.white.opacity(0.3), style: StrokeStyle(lineWidth: 0.5, dash: [4, 3]))

                            // Annotation tooltip
                            annotationLabel(for: selected)
                                .position(x: frame.origin.x + xPos, y: frame.origin.y - 4)
                        }
                    }
                }
            }
        }
    }

    private func closestPoint(to date: Date) -> HistoryPoint? {
        points.min(by: { abs($0.timestamp.timeIntervalSince(date)) < abs($1.timestamp.timeIntervalSince(date)) })
    }

    private func formatValue(_ value: Double) -> String {
        if abs(value) >= 100 {
            return String(format: "%.0f", value)
        } else {
            return String(format: "%.1f", value)
        }
    }
}

/// A contiguous run of history points sharing the same threshold color.
nonisolated struct ChartSegment {
    let color: Color
    let points: [HistoryPoint]
}

// MARK: - Sparkline View

/// Compact line chart using Swift Charts with threshold-colored segments
/// and Catmull-Rom interpolation for smooth curves. No axes — just the line.
struct SparklineView: View {
    let points: [HistoryPoint]
    let thresholdColor: (Double) -> Color

    private var yMin: Double {
        let values = points.map(\.value)
        let dataMin = values.min() ?? 0
        let dataMax = values.max() ?? 1
        let pad = max((dataMax - dataMin) * 0.3, 1)
        return max(0, dataMin - pad)
    }

    private var yMax: Double {
        let values = points.map(\.value)
        let dataMin = values.min() ?? 0
        let dataMax = values.max() ?? 1
        let pad = max((dataMax - dataMin) * 0.3, 1)
        return dataMax + pad
    }

    private var segments: [ChartSegment] {
        guard points.count >= 2 else { return [] }
        var result: [ChartSegment] = []
        var currentColor = thresholdColor(points[0].value)
        var currentPoints = [points[0]]

        for i in 1..<points.count {
            let color = thresholdColor(points[i].value)
            if color != currentColor {
                result.append(ChartSegment(color: currentColor, points: currentPoints))
                currentColor = color
                currentPoints = [points[i - 1]]
            }
            currentPoints.append(points[i])
        }
        result.append(ChartSegment(color: currentColor, points: currentPoints))
        return result
    }

    var body: some View {
        Chart {
            ForEach(Array(segments.enumerated()), id: \.offset) { idx, segment in
                ForEach(segment.points) { point in
                    LineMark(
                        x: .value("Time", point.timestamp),
                        y: .value("Value", point.value),
                        series: .value("Segment", idx)
                    )
                    .foregroundStyle(segment.color)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                    .interpolationMethod(.catmullRom)
                }
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: yMin ... yMax)
    }
}

// MARK: - Trend

/// Indicates whether a metric is rising, falling, or stable over the last hour.
/// Compares the average of the most recent hour to the average of the prior hours.
nonisolated enum Trend {
    case rising
    case falling
    case stable

    var systemImage: String {
        switch self {
        case .rising:  return "arrow.up.right"
        case .falling: return "arrow.down.right"
        case .stable:  return ""
        }
    }

    func color(for level: QualityLevel) -> Color {
        switch (self, level) {
        case (.falling, .good), (.falling, .moderate):
            return .green   // falling toward good
        case (.rising, .poor), (.rising, .veryPoor):
            return .red     // rising toward worse
        default:
            return .secondary
        }
    }

    /// Compare the average of the last hour to the average of the hour before that.
    /// Requires at least 2 points. Uses a 5% threshold to avoid noise.
    static func from(history: [HistoryPoint]) -> Trend {
        let oneHourAgo = Date().addingTimeInterval(-3600)
        let recentPoints = history.filter { $0.timestamp >= oneHourAgo }
        let olderPoints = history.filter { $0.timestamp < oneHourAgo }

        guard !recentPoints.isEmpty, !olderPoints.isEmpty else { return .stable }

        let recentAvg = recentPoints.map(\.value).reduce(0, +) / Double(recentPoints.count)
        let olderAvg = olderPoints.map(\.value).reduce(0, +) / Double(olderPoints.count)

        guard olderAvg > 0 else { return .stable }
        let change = (recentAvg - olderAvg) / olderAvg

        if change > 0.05 { return .rising }
        if change < -0.05 { return .falling }
        return .stable
    }
}

// MARK: - Menu Bar Metric

/// Which sensor metric to display in the menu bar icon.
enum MenuBarMetric: String, CaseIterable, Identifiable {
    case co2 = "co2"
    case pm25 = "pm25"
    case pm10 = "pm10"
    case temperature = "temperature"
    case humidity = "humidity"
    case tvocIndex = "tvocIndex"
    case noise = "noise"

    var id: String { rawValue }

    func label(unit: TemperatureUnit = .current, tvocUnit: TVOCUnit = .current) -> String {
        switch self {
        case .co2:         return "CO₂ (ppm)"
        case .pm25:        return "PM2.5 (µg/m³)"
        case .pm10:        return "PM10 (µg/m³)"
        case .temperature: return "Temperature (\(unit.symbol))"
        case .humidity:    return "Humidity (%)"
        case .tvocIndex:   return "eTVOC (\(tvocUnit.unitSuffix))"
        case .noise:       return "Noise (dB)"
        }
    }

    static func from(stored: String) -> MenuBarMetric {
        MenuBarMetric(rawValue: stored) ?? .co2
    }
}

enum MenuBarMetricSetting {
    private static let key = "menuBarMetric"
    static var metric: String {
        get { UserDefaults.standard.string(forKey: key) ?? "co2" }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

// MARK: - Temperature Unit

/// Display unit for temperature. The API always returns Celsius;
/// conversion to Fahrenheit is done client-side for display only.
enum TemperatureUnit: String, CaseIterable, Identifiable {
    case celsius = "celsius"
    case fahrenheit = "fahrenheit"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .celsius:    return "°C"
        case .fahrenheit: return "°F"
        }
    }

    var symbol: String { label }

    func convert(_ celsius: Double) -> Double {
        switch self {
        case .celsius:    return celsius
        case .fahrenheit: return celsius * 9 / 5 + 32
        }
    }

    static var current: TemperatureUnit {
        TemperatureUnit(rawValue: TemperatureUnitSetting.unit) ?? .celsius
    }
}

enum TemperatureUnitSetting {
    private static let key = "temperatureUnit"
    static var unit: String {
        get { UserDefaults.standard.string(forKey: key) ?? "celsius" }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

// MARK: - Data Source

/// How the app gets sensor data from the device.
enum DataSource: String, CaseIterable, Identifiable {
    case cloudAPI = "cloudAPI"
    case ble = "ble"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .cloudAPI: return "Cloud API"
        case .ble:      return "Bluetooth"
        }
    }

    static func from(stored: String) -> DataSource {
        DataSource(rawValue: stored) ?? .ble
    }
}

enum DataSourceSetting {
    private static let key = "dataSource"
    static var source: String {
        get { UserDefaults.standard.string(forKey: key) ?? "ble" }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

// MARK: - Poll Settings

/// How often the app polls the Qingping API for new data.
/// The device uploads every 10 min, but we poll every 60s to catch uploads promptly.
enum PollSettings {
    static let interval: TimeInterval = 60
}

// MARK: - Sensor Type (for persistent display order)

/// Represents one sensor metric. Used to build and persist the user-defined
/// sensor row order. All cases must be listed; new sensors added later will
/// be appended to existing stored orders automatically.
enum SensorType: String, CaseIterable, Identifiable, Codable {
    case co2         = "co2"
    case pm25        = "pm25"
    case pm10        = "pm10"
    case temperature = "temperature"
    case humidity    = "humidity"
    case tvocIndex   = "tvocIndex"
    case noise       = "noise"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .co2:         return "CO₂"
        case .pm25:        return "PM2.5"
        case .pm10:        return "PM10"
        case .temperature: return "Temperature"
        case .humidity:    return "Humidity"
        case .tvocIndex:   return "TVOC"
        case .noise:       return "Noise"
        }
    }

    var icon: String {
        switch self {
        case .co2:         return "carbon.dioxide.cloud"
        case .pm25:        return "aqi.medium"
        case .pm10:        return "aqi.low"
        case .temperature: return "thermometer.medium"
        case .humidity:    return "humidity"
        case .tvocIndex:   return "wind"
        case .noise:       return "waveform"
        }
    }
}

enum SensorOrderSetting {
    private static let key = "sensorOrder"

    static var order: [SensorType] {
        get {
            guard let data = UserDefaults.standard.data(forKey: key),
                  let stored = try? JSONDecoder().decode([SensorType].self, from: data) else {
                return SensorType.allCases
            }
            // Append any sensor types added in future app updates
            let missing = SensorType.allCases.filter { !stored.contains($0) }
            return stored + missing
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: key)
            }
        }
    }
}

// MARK: - TVOC Display Unit

/// Controls how the Sensirion VOC Index is displayed.
/// The device always reports a 0–500 unitless index; ppb and mg/m³ are
/// approximate conversions (1 index point ≈ 1 ppb ≈ 0.0049 mg/m³ TVOC).
enum TVOCUnit: String, CaseIterable, Identifiable {
    case vocIndex = "vocIndex"   // raw Sensirion index, 0–500
    case ppb      = "ppb"        // treated as ppb (1:1 with index)
    case mgm3     = "mgm3"       // mg/m³  (index × 4.9 / 1000)

    var id: String { rawValue }

    var label: String {
        switch self {
        case .vocIndex: return "VOC Index"
        case .ppb:      return "ppb"
        case .mgm3:     return "mg/m³"
        }
    }

    /// The unit label shown after the numeric value in the sensor row.
    var unitSuffix: String {
        switch self {
        case .vocIndex: return "Index"
        case .ppb:      return "ppb"
        case .mgm3:     return "mg/m³"
        }
    }

    /// Converts a raw VOC index value to the chosen display unit.
    func convert(_ index: Double) -> Double {
        switch self {
        case .vocIndex, .ppb: return index
        case .mgm3:           return (index * 4.9) / 1000.0
        }
    }

    /// Returns a formatted string for the given raw index value.
    func format(_ index: Double) -> String {
        let v = convert(index)
        switch self {
        case .vocIndex, .ppb: return String(format: "%.0f", v)
        case .mgm3:           return String(format: "%.2f", v)
        }
    }

    static var current: TVOCUnit {
        TVOCUnit(rawValue: TVOCUnitSetting.unit) ?? .vocIndex
    }
}

enum TVOCUnitSetting {
    private static let key = "tvocUnit"
    static var unit: String {
        get { UserDefaults.standard.string(forKey: key) ?? "vocIndex" }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}
