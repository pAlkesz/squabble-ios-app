/// Where a home tile's title and "See all" lead: a page pushed on home's stack, or another tab.
enum HomeTileDestination: Hashable {
    case page(HomeRoute)
    case tab(AppTab)
}
