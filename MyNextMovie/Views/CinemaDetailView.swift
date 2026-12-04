import MapKit
import SwiftUI

private let cinemaMapHeight: CGFloat = 260
private let lookAroundHeight: CGFloat = 200
private let routeLineWidth: CGFloat = 5

/// One cinema: the map with the way there, address, travel time, links and Look Around.
struct CinemaDetailView: View {
    @State private var viewModel: CinemaDetailViewModel
    @State private var cameraPosition = MapCameraPosition.automatic
    @State private var lookAroundScene: MKLookAroundScene?

    init(viewModel: CinemaDetailViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        List {
            mapSection
            addressSection
            wayThereSection
            linksSection
            lookAroundSection
        }
        .navigationTitle(viewModel.cinema.name)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: viewModel.travelMode) { await loadRoute() }
        .task { lookAroundScene = await findLookAroundScene(viewModel.cinema) }
    }

    private var mapSection: some View {
        Section {
            Map(position: $cameraPosition) {
                UserAnnotation()
                cinemaMarker
                MapPolyline(viewModel.route.line).stroke(.tint, lineWidth: routeLineWidth)
            }
            .frame(height: cinemaMapHeight)
            .listRowInsets(EdgeInsets())
        }
    }

    private var cinemaMarker: some MapContent {
        Marker(
            viewModel.cinema.name,
            systemImage: symbolNameCinema,
            coordinate: cinemaCoordinate(viewModel.cinema)
        )
    }

    private var addressSection: some View {
        Section {
            LabeledContent("Address", value: viewModel.cinema.address)
            distanceRow
        }
    }

    @ViewBuilder
    private var distanceRow: some View {
        let distance = formattedDistance(viewModel.cinema.distanceInMeters)
        if !distance.isEmpty {
            LabeledContent("Distance", value: distance)
        }
    }

    private var wayThereSection: some View {
        Section("Way There") {
            Picker("Travel mode", selection: $viewModel.travelMode) {
                Text("Walk").tag(TravelMode.walking)
                Text("Drive").tag(TravelMode.driving)
            }
            .pickerStyle(.segmented)
            routeStatus
        }
    }

    @ViewBuilder
    private var routeStatus: some View {
        if !viewModel.canFindRoute {
            Text("Turn on location to see the way from where you are.")
                .foregroundStyle(.secondary)
        } else {
            switch viewModel.routeState {
            case .idle, .loading:
                ProgressView()
            case .loaded:
                Label(routeSummary(viewModel.route), systemImage: travelModeSymbolName)
            case .failed:
                Text(viewModel.errorMessage).foregroundStyle(.red)
            }
        }
    }

    private var linksSection: some View {
        Section {
            Button("Directions in Maps", systemImage: symbolNameDirections) {
                openCinemaInMaps(viewModel.cinema, travelMode: viewModel.travelMode)
            }
            phoneLink
            websiteLink
        }
    }

    @ViewBuilder
    private var phoneLink: some View {
        if let address = phoneURL(viewModel.cinema) {
            Link(destination: address) {
                Label(viewModel.cinema.phoneNumber, systemImage: symbolNamePhone)
            }
        }
    }

    @ViewBuilder
    private var websiteLink: some View {
        if let address = websiteURL(viewModel.cinema) {
            Link(destination: address) {
                Label("Website", systemImage: symbolNameWebsite)
            }
        }
    }

    @ViewBuilder
    private var lookAroundSection: some View {
        if let lookAroundScene {
            Section("Look Around") {
                lookAroundPreview(lookAroundScene)
            }
        }
    }

    private func lookAroundPreview(_ scene: MKLookAroundScene) -> some View {
        LookAroundPreview(initialScene: scene)
            .frame(height: lookAroundHeight)
            .listRowInsets(EdgeInsets())
    }

    private var travelModeSymbolName: String {
        switch viewModel.travelMode {
        case .walking:
            return symbolNameWalking
        case .driving:
            return symbolNameDriving
        }
    }

    /// After each Walk or Drive the route is found again and the map frames it.
    private func loadRoute() async {
        await viewModel.loadRoute()
        withAnimation {
            cameraPosition = .automatic
        }
    }
}

#Preview {
    NavigationStack {
        CinemaDetailView(
            viewModel: CinemaDetailViewModel(
                cinema: wroclawCinemas[0],
                userLocation: fallbackUserLocation,
                findRoute: { _, _, _ in noRoute }
            )
        )
    }
}
