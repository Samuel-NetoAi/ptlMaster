/// Páginas canônicas expostas pela navegação inferior de qualquer canal.
enum ChannelPage { home, live, explore, profile }

class ChannelSectionRequirement {
  const ChannelSectionRequirement({
    required this.role,
    required this.type,
    required this.dataSource,
    this.variant,
  });

  final String role;
  final String type;
  final String dataSource;
  final String? variant;
}

class ChannelPageContract {
  const ChannelPageContract({
    required this.page,
    required this.title,
    required this.subtitle,
    required this.allowedSectionTypes,
    this.requiredSections = const [],
    this.showsCategories = false,
    this.showsSearchField = false,
  });

  final ChannelPage page;
  final String title;
  final String subtitle;
  final Set<String> allowedSectionTypes;
  final List<ChannelSectionRequirement> requiredSections;
  final bool showsCategories;
  final bool showsSearchField;

  static const pages = <ChannelPage, ChannelPageContract>{
    ChannelPage.home: ChannelPageContract(
      page: ChannelPage.home,
      title: '',
      subtitle: '',
      showsCategories: true,
      allowedSectionTypes: {
        'featured_live',
        'poster_carousel',
        'continue_watching',
      },
      requiredSections: [
        ChannelSectionRequirement(
          role: 'hero',
          type: 'featured_live',
          dataSource: 'main_channel',
        ),
        ChannelSectionRequirement(
          role: 'exclusives',
          type: 'poster_carousel',
          dataSource: 'exclusives',
          variant: 'portrait',
        ),
        ChannelSectionRequirement(
          role: 'topTen',
          type: 'poster_carousel',
          dataSource: 'trending',
          variant: 'ranked',
        ),
        ChannelSectionRequirement(
          role: 'continueWatching',
          type: 'continue_watching',
          dataSource: 'continue_watching',
        ),
      ],
    ),
    ChannelPage.live: ChannelPageContract(
      page: ChannelPage.live,
      title: 'Ao vivo',
      subtitle: 'Programação semanal em tempo real',
      allowedSectionTypes: {'featured_live', 'daily_schedule'},
    ),
    ChannelPage.explore: ChannelPageContract(
      page: ChannelPage.explore,
      title: 'Explorar',
      subtitle: 'Descubra histórias, pessoas e tendências',
      allowedSectionTypes: {'poster_carousel', 'social_feed', 'clips_grid'},
    ),
    ChannelPage.profile: ChannelPageContract(
      page: ChannelPage.profile,
      title: 'Perfil',
      subtitle: 'Sua conta, preferências e biblioteca',
      allowedSectionTypes: {'continue_watching', 'poster_carousel'},
    ),
  };

  static ChannelPageContract forPage(ChannelPage page) => pages[page]!;

  static String surfaceKey(ChannelPage page) => 'channel-page-${page.name}';
}
