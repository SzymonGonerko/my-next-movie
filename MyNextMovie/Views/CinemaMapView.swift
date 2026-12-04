import MapKit
import SwiftUI

/// Where the map is shown: as a tab, or in a sheet over the movie details with "Done".
enum CinemaMapPlacement {
    case tab
    case sheet
}

/// Part of the screen height taken by the map.
private let mapHeightFraction: CGFloat = 0.45
private let selectedRowOpacity = 0.15

/// Cinemas on a map and in a list, the closest first. Each cinema opens its own screen.
struct CinemaMapView: View {
    @State private var viewModel: CinemaMapViewModel
    @State private var cameraPosition = MapCameraPosition.region(wroclawMapRegion)
    @State private var path: [Cinema] = []
    @Environment(\.dismiss) private var dismiss

    private let findRoute: CinemaRouteFinder
    private let placement: CinemaMapPlacement

    init(
        viewModel: CinemaMapViewModel,
        findRoute: @escaping CinemaRouteFinder,
        placement: CinemaMapPlacement
    ) {
        _viewModel = State(initialValue: viewModel)
        self.findRoute = findRoute
        self.placement = placement
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                map
                locationNotice
                cinemaList
            }
            .navigationTitle("Cinemas")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Cinema.self, destination: cinemaDetail)
            .toolbar { doneButton }
            .task { await viewModel.locateUserIfNeeded() }
        }
    }

    private var map: some View {
        Map(position: $cameraPosition, selection: mapSelection) {
            UserAnnotation()
            ForEach(viewModel.cinemas, content: cinemaMarker)
        }
        .mapStyle(.standard(emphasis: .muted, pointsOfInterest: .excludingAll))
        .mapControls {
            MapUserLocationButton()
            MapCompass()
        }
        .onMapCameraChange { context in
            viewModel.visibleRegion = context.region
        }
        .containerRelativeFrame(.vertical) { height, _ in
            height * mapHeightFraction
        }
    }

    private func cinemaMarker(_ cinema: Cinema) -> some MapContent {
        Marker(cinema.name, systemImage: symbolNameCinema, coordinate: cinemaCoordinate(cinema))
            .tag(cinema.id)
    }

    /// A pin selects the row. The map has no selection for `noCinemaSelected`.
    private var mapSelection: Binding<String?> {
        return Binding(
            get: { viewModel.selectedCinemaId.isEmpty ? nil : viewModel.selectedCinemaId },
            set: { cinemaId in viewModel.selectedCinemaId = cinemaId ?? noCinemaSelected }
        )
    }

    @ViewBuilder
    private var locationNotice: some View {
        if viewModel.isLocationUnavailable {
            Label(
                "Turn on location to see distances and routes.",
                systemImage: symbolNameLocationOff
            )
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, spacingSmall)
                .background(Color(.secondarySystemBackground))
        }
    }

    private var cinemaList: some View {
        ScrollViewReader { proxy in
            List(viewModel.cinemas) { cinema in
                cinemaRow(cinema)
            }
            .listStyle(.plain)
            .onChange(of: viewModel.selectedCinemaId) { _, cinemaId in
                scrollToCinema(cinemaId, proxy)
            }
        }
    }

    private func cinemaRow(_ cinema: Cinema) -> some View {
        CinemaRow(
            cinema: cinema,
            isSelected: cinema.id == viewModel.selectedCinemaId,
            select: { selectCinemaFromList(cinema) },
            showDetails: { path.append(cinema) }
        )
    }

    @ViewBuilder
    private var doneButton: some View {
        if placement == .sheet {
            Button("Done") {
                dismiss()
            }
        }
    }

    private func cinemaDetail(_ cinema: Cinema) -> some View {
        let detailViewModel = CinemaDetailViewModel(
            cinema: cinema,
            userLocation: viewModel.userLocation,
            findRoute: findRoute
        )
        return CinemaDetailView(viewModel: detailViewModel)
    }

    /// A row selects its cinema and moves the map to it.
    private func selectCinemaFromList(_ cinema: Cinema) {
        viewModel.toggleCinema(cinema.id)
        if viewModel.selectedCinemaId != cinema.id {
            return
        }
        viewModel.visibleRegion = regionMoved(
            viewModel.visibleRegion,
            to: cinemaCoordinate(cinema)
        )
        withAnimation {
            cameraPosition = .region(viewModel.visibleRegion)
        }
    }

    private func scrollToCinema(_ cinemaId: String, _ proxy: ScrollViewProxy) {
        if cinemaId == noCinemaSelected {
            return
        }
        withAnimation {
            proxy.scrollTo(cinemaId, anchor: .center)
        }
    }
}

/// Name, address and distance. Tapping the row selects the cinema, the info button opens it.
private struct CinemaRow: View {
    let cinema: Cinema
    let isSelected: Bool
    let select: () -> Void
    let showDetails: () -> Void

    var body: some View {
        HStack(spacing: spacingMedium) {
            Button(action: select) {
                cinemaText
            }
            .buttonStyle(.plain)
            Button(action: showDetails) {
                Image(systemName: symbolNameDetails)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Details of " + cinema.name)
        }
        .listRowBackground(rowBackground)
    }

    private var cinemaText: some View {
        HStack(spacing: spacingMedium) {
            nameAndAddress
            Spacer()
            Text(formattedDistance(cinema.distanceInMeters))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
    }

    private var nameAndAddress: some View {
        VStack(alignment: .leading, spacing: spacingExtraSmall) {
            Text(cinema.name).font(.headline)
            Text(cinema.address)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var rowBackground: Color {
        return isSelected ? Color.accentColor.opacity(selectedRowOpacity) : Color.clear
    }
}

#Preview {
    CinemaMapView(
        viewModel: CinemaMapViewModel(cinemas: wroclawCinemas, findUserLocation: findUserLocation),
        findRoute: { _, _, _ in noRoute },
        placement: .tab
    )
}
