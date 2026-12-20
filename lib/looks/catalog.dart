/// Stable keys identify treatments, never their position in the browser.
/// A photo stores the full versioned settings, not a reference into this list.
class LookDefinition {
  final String id, group, name, tags;
  final int version;
  final num amount;
  final Map<String, dynamic> settings;
  const LookDefinition(
    this.id,
    this.group,
    this.name,
    this.tags,
    this.settings, {
    this.version = 1,
    this.amount = 100,
  });

  factory LookDefinition.saved(String name, Map<String, dynamic> recipe) {
    final layer = recipe['look'];
    return LookDefinition(
      'user:$name',
      myLooks,
      name,
      'custom saved',
      layer?['settings'] ?? recipe,
      version: layer?['version'] ?? 1,
      amount: layer?['amount'] ?? 100,
    );
  }

  Map<String, dynamic> snapshot([num? strength]) => {
    'id': id,
    'name': name,
    'version': version,
    'amount': (strength ?? amount).clamp(0, 100),
    'settings': settings,
  };

  bool matches(String query) {
    final text =
        '$name $group $tags ${group == mono ? 'bw b&w monochrome grayscale' : ''}'
            .toLowerCase();
    return query
        .toLowerCase()
        .trim()
        .split(RegExp(r'\s+'))
        .every(text.contains);
  }
}

const mono = 'Black & White',
    portrait = 'Portrait',
    film = 'Film',
    cinema = 'Cinematic',
    landscape = 'Landscape',
    everyday = 'Everyday',
    street = 'Travel & Street',
    golden = 'Golden Hour',
    night = 'Night',
    vintage = 'Vintage & Toned',
    myLooks = 'My Looks',
    favorites = 'Favorites',
    recents = 'Recents';

Map<String, List<LookDefinition>> groups() {
  final result = <String, List<LookDefinition>>{};
  for (final look in builtIns) {
    (result[look.group] ??= []).add(look);
  }
  return result;
}

LookDefinition? findById(String id) =>
    builtIns.where((e) => e.id == id).firstOrNull;
List<LookDefinition> search(String query) =>
    builtIns.where((e) => e.matches(query)).toList();

// The weights are linear R/G/B contributions to a neutral print. Keep their
// sum constant so a gray step wedge doesn't change with the filter color.
// dart format off
const builtIns = [
  LookDefinition('silver', mono, 'Silver print', 'classic silver gelatin', {
    'mono':[24,68,8], 'contrast':26, 'shadows':11, 'curve':[[0,.03],[.28,.24],[.64,.69],[1,.98]], 'highlights':-15, 'clarity':20, 'grain':12,
  }),
  LookDefinition('soft-skin', mono, 'Soft Skin', 'portrait luminous warm', {
    'mono':[52,42,6], 'contrast':-17, 'exposure':.14, 'clarity':-16, 'highlights':-18, 'blacks':5,
  }),
  LookDefinition('hard-noir', mono, 'Hard Noir', 'street dramatic deep shadows', {
    'mono':[31,61,8], 'contrast':49, 'shadows':-16, 'highlights':-29, 'whites':-24, 'vignette':36, 'grain':15, 'curve':[[0,.045],[.35,.35],[.8,.84],[1,.965]],
  }),
  LookDefinition('red-sky', mono, 'Red Filter Sky', 'landscape dark blue clouds', {
    'mono':[85,14,1], 'contrast':22, 'highlights':-23, 'clarity':24, 'vignette':12,
  }),
  LookDefinition('high-key', mono, 'High Key', 'bright airy portrait', {
    'mono':[39,55,6], 'exposure':.56, 'contrast':-22, 'shadows':31, 'highlights':-36, 'whites':-10,
  }),
  LookDefinition('fine-grain', mono, 'Fine Grain', 'documentary film texture', {
    'mono':[20,65,15], 'grain':29, 'sharpen':16, 'highlights':-9, 'blacks':6,
  }),
  LookDefinition('ortho', mono, 'Ortho Blue', 'blue filter water freckles', {
    'mono':[3,33,64], 'contrast':14, 'highlights':-18, 'shadows':8, 'grain':9,
  }),
  LookDefinition('leaf', mono, 'Green Filter', 'foliage forest spring', {
    'mono':[7,89,4], 'clarity':13, 'shadows':26, 'highlights':-10, 'whites':-6,
  }),
  LookDefinition('newsprint', mono, 'Newsprint', 'matte rough press faded', {
    'mono':[30,55,15], 'blacks':34, 'grain':43, 'highlights':-17, 'curve':[[0,.08],[.28,.32],[.7,.75],[1,.92]],
  }),
  LookDefinition('graphite', mono, 'Graphite', 'graphic crisp architecture', {
    'mono':[12,61,27], 'contrast':31, 'shadows':19, 'clarity':48, 'sharpen':27, 'highlights':-12,
  }),
  LookDefinition('platinum', mono, 'Platinum', 'soft matte delicate luminous', {
    'mono':[29,51,20], 'curve':[[0,.115],[.24,.29],[.6,.58],[1,.9]], 'clarity':-9, 'grain':6,
  }),
  LookDefinition('stage', mono, 'Stage Door', 'spotlight portrait night', {
    'mono':[64,27,9], 'exposure':-.28, 'contrast':28, 'highlights':12, 'vignette':57,
  }),
  LookDefinition('alabaster', mono, 'Alabaster', 'white snow mist low contrast', {
    'mono':[16,41,43], 'exposure':.22, 'contrast':-28, 'blacks':17, 'shadows':28, 'whites':-7, 'clarity':-24,
  }),
  LookDefinition('cinder', mono, 'Cinder', 'low key charcoal quiet', {
    'mono':[13,76,11], 'exposure':-.48, 'blacks':14, 'highlights':-25, 'vignette':21, 'grain':16,
  }),
  LookDefinition('yellow-glass', mono, 'Yellow Glass', 'sunlight landscape sand', {
    'mono':[47,52,1], 'curve':[[0,.03],[.22,.195],[.56,.64],[1,.975]], 'clarity':14,
  }),
  LookDefinition('contact', mono, 'Contact Proof', 'neutral reference clean linear', {'mono':[21,72,7]}),

  LookDefinition('porcelain', portrait, 'Porcelain', 'soft luminous skin', {'exposure':.25,'temperature':6,'contrast':-9,'saturation':-15,'tint':7,'shadows':15,'clarity':-10}),
  LookDefinition('window', portrait, 'Window Light', 'open shadows natural', {'exposure':.32,'highlights':-29,'shadows':25,'whites':-8,'temperature':-8,'vibrance':8}),
  LookDefinition('warm-skin', portrait, 'Warm Skin', 'bronze honey', {'temperature':25,'tint':6,'sat':[0,-10,-12,-16,0,0,0,0],'lum':[5,12,0,0,0,0,0,0],'highlights':-12}),
  LookDefinition('rose', portrait, 'Rose Linen', 'blush pink spring floral', {'tint':18,'saturation':-20,'blacks':12,'red':[[0,.05],[.5,.55],[1,1]],'highlights':-12}),
  LookDefinition('studio', portrait, 'Studio Flash', 'editorial crisp clear', {'contrast':24,'sharpen':24,'highlights':-21,'shadows':12,'saturation':-7,'vignette':11}),
  LookDefinition('umber', portrait, 'Burnished Umber', 'low key rich earth', {'exposure':-.26,'temperature':18,'sat':[-6,-7,-24,-50,-42,-31,-25,0],'contrast':13,'vignette':33}),
  LookDefinition('veil', portrait, 'Silk Veil', 'pastel bloom bridal', {'blacks':26,'temperature':12,'clarity':-28,'shadows':18,'contrast':-17,'saturation':-9,'whites':-11}),
  LookDefinition('slate', portrait, 'Slate Backdrop', 'cool muted editorial', {'temperature':-14,'sat':[0,9,-23,-49,-31,-40,-42,-18],'lum':[4,14,0,0,-8,-7,0,0],'blacks':4,'vignette':20}),
  LookDefinition('candle', portrait, 'Candlelight', 'amber indoor intimate', {'temperature':37,'vignette':42,'highlights':-18,'shadows':15,'contrast':-10,'grain':8}),
  LookDefinition('pearl', portrait, 'Pearl Grey', 'subdued classic cool', {'saturation':-49,'exposure':.16,'blue':[[0,.07],[.35,.39],[1,1]],'contrast':7,'highlights':-15}),
  LookDefinition('garden', portrait, 'Garden Party', 'foliage green outdoor', {'hue':[0,0,9,31,0,0,0,0],'sat':[5,0,-23,-22,0,0,0,0],'lum':[0,9,0,-23,0,0,0,0],'vibrance':18,'tint':-15,'shadows':18,'vignette':23,'temperature':8}),
  LookDefinition('silhouette', portrait, 'Backlit Halo', 'sun flare luminous', {'shadows':43,'contrast':9,'temperature':11,'clarity':-14,'vignette':-20,'highlights':-17}),

  LookDefinition('quiet-film', film, 'Quiet film', 'pastel matte analogue', {'contrast':-12,'highlights':-25,'shadows':12,'blacks':22,'saturation':-17,'temperature':9,'grain':18}),
  LookDefinition('negative', film, 'Faded Negative', 'matte washed mint', {'curve':[[0,.18],[.24,.27],[.55,.58],[1,.93]],'tint':-15,'saturation':-26,'grain':22}),
  LookDefinition('slide', film, 'Rich Slide', 'deep color chrome', {'contrast':29,'highlights':-27,'vibrance':29,'saturation':12,'temperature':-5,'sharpen':14}),
  LookDefinition('reversal', film, 'Cross Process', 'acid green gold split', {'red':[[0,.06],[.35,.27],[.72,.83],[1,1]],'blue':[[0,.13],[.33,.44],[.8,.64],[1,.87]],'tint':-18,'grain':12}),
  LookDefinition('tungsten', film, 'Tungsten Roll', 'indoor cobalt daylight', {'temperature':-42,'contrast':15,'blacks':9,'grain':18,'saturation':9,'highlights':-19}),
  LookDefinition('apricot', film, 'Apricot 200', 'pale peach summer', {'temperature':22,'tint':12,'exposure':.18,'blacks':17,'highlights':-23,'sat':[8,3,0,-24,-16,-12,0,0],'grain':12}),
  LookDefinition('instant', film, 'Instant Square', 'toy camera print', {'curve':[[0,.13],[.3,.24],[.56,.63],[1,.94]],'saturation':-24,'temperature':18,'vignette':52,'grain':25}),
  LookDefinition('push', film, 'Push Two', 'gritty press fast', {'contrast':38,'grain':46,'shadows':-4,'highlights':-18,'saturation':-16,'vignette':17}),
  LookDefinition('wash', film, 'Lavender Wash', 'pastel violet haze', {'blue':[[0,.17],[.42,.51],[1,.97]],'tint':17,'shadows':19,'saturation':-19,'highlights':-22}),
  LookDefinition('print400', film, 'Print 400', 'documentary green grain', {'tint':-16,'vibrance':17,'contrast':11,'grain':26,'shadows':18,'highlights':-16,'hue':[0,0,0,16,0,-14,0,0]}),
  LookDefinition('redscale', film, 'Redscale', 'rust orange experimental', {'temperature':57,'red':[[0,.06],[.46,.6],[1,1]],'saturation':-29,'tint':11,'vignette':20,'grain':17}),
  LookDefinition('surf', film, 'Surf Chrome', 'aqua bright beach', {'hue':[0,0,-10,0,0,-34,0,0],'sat':[12,0,0,0,13,24,0,0],'exposure':.26,'highlights':-30,'blacks':8,'grain':8}),

  LookDefinition('copper-dusk', cinema, 'Copper Dusk', 'teal orange split', {'contrast':19,'saturation':-10,'red':[[0,0],[.3,.24],[.76,.84],[1,1]],'blue':[[0,.085],[.28,.37],[.8,.7],[1,.96]],'vignette':21}),
  LookDefinition('cool-shadows', cinema, 'Cool Shadows', 'steel blue split', {'blue':[[0,.14],[.26,.39],[.66,.69],[1,1]],'red':[[0,0],[.3,.24],[1,1]],'contrast':12,'vignette':20}),
  LookDefinition('muted-drama', cinema, 'Muted Drama', 'bleach bypass gritty', {'saturation':-62,'contrast':33,'clarity':25,'highlights':-25,'grain':13}),
  LookDefinition('widescreen', cinema, 'Widescreen', 'warm widescreen drama', {'temperature':14,'contrast':19,'blacks':10,'vignette':35,'highlights':-31,'sat':[6,12,-29,-52,-26,-12,0,0]}),
  LookDefinition('crime', cinema, 'Cold Case', 'cyan blue detective', {'temperature':-29,'tint':-24,'contrast':22,'saturation':-28,'shadows':-12,'vignette':29}),
  LookDefinition('western', cinema, 'Frontier', 'dusty western ochre', {'temperature':31,'tint':-10,'sat':[0,6,5,-31,-63,-54,-30,-22],'grain':21,'highlights':-15,'clarity':22}),
  LookDefinition('ruby', cinema, 'Velvet Curtain', 'red burgundy stage', {'red':[[0,.075],[.37,.46],[1,1]],'contrast':27,'tint':18,'vignette':48,'highlights':-17,'saturation':-9}),
  LookDefinition('moss', cinema, 'Moss Light', 'green dystopian', {'tint':-36,'temperature':9,'saturation':-38,'curve':[[0,.06],[.32,.24],[.66,.59],[1,.95]]}),
  LookDefinition('polar', cinema, 'Polar Silence', 'desaturated arctic', {'saturation':-55,'temperature':-27,'shadows':27,'curve':[[0,.09],[.42,.48],[1,.98]]}),
  LookDefinition('epic', cinema, 'Day for Night', 'twilight moon blue', {'exposure':-.94,'temperature':-46,'contrast':9,'blacks':6,'vignette':30,'highlights':-25}),

  LookDefinition('alpine', landscape, 'Alpine air', 'mountains clear cool', {'contrast':14,'highlights':-33,'shadows':20,'temperature':-7,'vibrance':22,'clarity':18,'sharpen':15}),
  LookDefinition('pine', landscape, 'Pine Valley', 'forest fir dark green', {'hue':[0,0,30,28,0,0,0,0],'sat':[0,0,-13,24,8,0,0,0],'lum':[0,0,-9,-21,0,0,0,0],'tint':-8,'vignette':23,'clarity':22}),
  LookDefinition('desert', landscape, 'Desert Light', 'red sand dunes sky', {'temperature':16,'contrast':20,'clarity':26,'sat':[11,19,4,-15,0,15,0,0],'lum':[0,4,0,0,-14,-24,0,0],'highlights':-21}),
  LookDefinition('lagoon', landscape, 'Lagoon', 'tropical cyan ocean', {'hue':[0,0,0,9,-17,-41,0,0],'sat':[0,0,4,5,25,20,0,0],'lum':[0,0,0,0,28,24,0,0],'shadows':31,'highlights':-16,'vibrance':18}),
  LookDefinition('autumn', landscape, 'Leaf Fire', 'autumn rust yellow', {'hue':[0,-8,-43,-72,0,0,0,0],'sat':[9,19,20,9,-13,-20,0,0],'temperature':23,'contrast':12,'vignette':14}),
  LookDefinition('storm', landscape, 'Storm Front', 'clouds detail weather', {'exposure':-.19,'highlights':-44,'clarity':50,'contrast':25,'temperature':-13,'saturation':-23,'shadows':12}),
  LookDefinition('mist', landscape, 'Morning Mist', 'pale fog low contrast', {'contrast':-33,'shadows':22,'temperature':-12,'clarity':-32,'saturation':-30,'blacks':14}),
  LookDefinition('snow', landscape, 'Snow Field', 'cool winter high key', {'exposure':.48,'temperature':-16,'highlights':-29,'whites':-11,'contrast':10,'shadows':13,'saturation':-16}),
  LookDefinition('range', landscape, 'Open Range', 'dynamic light dark detail', {'shadows':56,'highlights':-42,'clarity':32,'contrast':7,'vibrance':24,'sharpen':16}),
  LookDefinition('fjord', landscape, 'Deep Fjord', 'water navy blue', {'lum':[0,0,0,-7,-23,-45,0,0],'temperature':-22,'saturation':6,'contrast':18,'tint':-6,'vignette':26}),

  LookDefinition('clean', everyday, 'Clean Color', 'natural balanced', {'vibrance':17,'highlights':-11,'contrast':7,'shadows':9}),
  LookDefinition('soft-day', everyday, 'Soft Daylight', 'bright balanced', {'exposure':.15,'contrast':-15,'highlights':-16,'temperature':8,'blacks':8}),
  LookDefinition('true', everyday, 'True Contrast', 'clear neutral', {'contrast':25,'highlights':-9,'whites':-12,'clarity':14}),
  LookDefinition('sugar', everyday, 'Fresh Start', 'cheerful bright pop', {'exposure':.26,'vibrance':35,'shadows':22,'highlights':-24,'saturation':6}),
  LookDefinition('rain', everyday, 'Overcast', 'soft gray silver', {'temperature':-8,'tint':-4,'saturation':-25,'highlights':-19,'clarity':-13}),
  LookDefinition('cream', everyday, 'Buttercream', 'warm creamy comfort', {'temperature':19,'contrast':-15,'saturation':-16,'shadows':16,'tint':-6}),
  LookDefinition('frame', everyday, 'Center Stage', 'focus natural vignette', {'vignette':50,'exposure':.16,'sharpen':26,'highlights':-9}),
  LookDefinition('album', everyday, 'Family Album', 'warm rich keepsake', {'tint':10,'temperature':11,'contrast':16,'blacks':5,'saturation':12,'highlights':-13,'shadows':20,'red':[[0,.035],[.46,.51],[1,1]],'vignette':21}),

  LookDefinition('market', street, 'Market Color', 'bold primary travel', {'contrast':24,'shadows':16,'highlights':-19,'vibrance':42,'saturation':16,'sat':[18,6,12,-23,0,22,0,8],'lum':[6,0,8,0,0,-15,0,0]}),
  LookDefinition('pavement', street, 'Rainy Pavement', 'steel reflections cool', {'temperature':-23,'contrast':16,'sat':[10,0,-28,-42,-13,7,-15,0],'blacks':12,'highlights':-23,'clarity':27}),
  LookDefinition('concrete', street, 'Concrete', 'city neutral architecture', {'saturation':-45,'sharpen':23,'clarity':33,'shadows':22,'highlights':-26}),
  LookDefinition('bus', street, 'Red Bus', 'selective red', {'sat':[29,-28,-82,-92,-89,-86,-80,-43],'contrast':17,'grain':14}),
  LookDefinition('bazaar', street, 'Spice Bazaar', 'gold hot spice', {'temperature':34,'tint':7,'vibrance':24,'contrast':23,'highlights':-24,'shadows':12,'clarity':15}),
  LookDefinition('coast', street, 'Coastal Road', 'blue sky bright', {'temperature':-11,'whites':-20,'hue':[0,0,6,0,8,18,0,0],'saturation':14,'shadows':25,'lum':[0,11,0,0,0,-17,0,0]}),
  LookDefinition('metro', street, 'Metro Lines', 'subway fluorescent', {'tint':-24,'temperature':-9,'shadows':10,'contrast':29,'vignette':27,'grain':20}),
  LookDefinition('postcard', street, 'Postcard', 'sunny faded print', {'curve':[[0,.105],[.21,.235],[.62,.72],[1,.97]],'saturation':15,'temperature':9,'grain':12}),

  LookDefinition('golden-hour', golden, 'Golden hour', 'sunset warm', {'temperature':22,'tint':4,'highlights':-24,'shadows':-9,'contrast':9,'vibrance':14,'vignette':18}),
  LookDefinition('amber', golden, 'Amber Haze', 'glow warm flare', {'temperature':42,'contrast':-18,'blacks':19,'clarity':-22,'highlights':-22,'saturation':-9}),
  LookDefinition('last-light', golden, 'Last Light', 'dark rim sunset', {'temperature':24,'tint':16,'exposure':-.39,'contrast':26,'highlights':-11,'vignette':21}),
  LookDefinition('peach', golden, 'Peach Sky', 'pink clouds cotton', {'red':[[0,.02],[.44,.51],[1,1]],'blue':[[0,.12],[.6,.58],[1,.91]],'tint':20,'shadows':27,'highlights':-16}),
  LookDefinition('straw', golden, 'Straw Gold', 'sunlit fields yellow', {'temperature':31,'tint':-21,'contrast':-4,'exposure':.16,'highlights':-17,'sat':[0,4,12,0,-24,-26,0,0]}),
  LookDefinition('ember', golden, 'Ember', 'fire silhouette crimson', {'temperature':46,'contrast':33,'tint':13,'highlights':-24,'sat':[15,14,0,-14,0,0,0,0],'shadows':-11}),
  LookDefinition('halo', golden, 'Honey Bloom', 'bright yellow glow', {'exposure':.39,'temperature':26,'vignette':-18,'clarity':-28,'highlights':-34,'vibrance':17}),
  LookDefinition('sundial', golden, 'Sundial', 'copper blue split', {'blue':[[0,.075],[.2,.26],[.58,.46],[1,.81]],'temperature':10,'contrast':14,'highlights':-15,'blacks':6,'clarity':12}),

  LookDefinition('nocturne', night, 'Nocturne', 'moody indigo', {'exposure':-.65,'contrast':21,'highlights':-8,'temperature':-20,'tint':8,'shadows':13,'saturation':-12,'vignette':24}),
  LookDefinition('neon', night, 'Neon Rain', 'magenta blue electric', {'temperature':-25,'tint':26,'vibrance':41,'sat':[15,-13,-26,-22,16,26,19,18],'contrast':21,'highlights':-19,'vignette':19}),
  LookDefinition('blue-hour', night, 'Blue Hour', 'cool dusk navy', {'temperature':-36,'exposure':-.22,'shadows':25,'highlights':-16,'hue':[0,0,0,0,9,13,0,0],'vibrance':18}),
  LookDefinition('sodium', night, 'Sodium Vapor', 'streetlight yellow', {'temperature':49,'tint':-19,'exposure':-.27,'vignette':44,'saturation':-23,'grain':14}),
  LookDefinition('starlight', night, 'Starlight', 'clear dark sky denoise', {'shadows':41,'highlights':-24,'contrast':25,'temperature':-13,'chroma':44,'denoise':20,'sharpen':20,'clarity':24}),
  LookDefinition('subtle-night', night, 'After Hours', 'low light muted', {'contrast':-7,'exposure':-.52,'blacks':10,'saturation':-39,'highlights':-26,'grain':22}),
  LookDefinition('plum', night, 'Violet Arcade', 'purple night neon', {'red':[[0,.07],[.38,.4],[1,1]],'blue':[[0,.14],[.4,.55],[1,1]],'contrast':23,'tint':24,'exposure':-.23,'vignette':25}),
  LookDefinition('harbor', night, 'Harbor Lights', 'turquoise cyan city', {'temperature':-24,'tint':-25,'hue':[0,-9,0,0,-13,-35,0,0],'saturation':8,'contrast':21,'highlights':-17,'shadows':12}),

  LookDefinition('sepia', vintage, 'Sepia', 'brown warm print', {'mono':[34,60,6],'blacks':8,'red':[[0,.05],[.5,.58],[1,1]],'blue':[[0,.02],[.5,.39],[1,.9]],'grain':16}),
  LookDefinition('selenium', vintage, 'Selenium', 'cool violet print', {'mono':[25,51,24],'blue':[[0,.09],[.36,.415],[1,1]],'contrast':17,'grain':11}),
  LookDefinition('paper', vintage, 'Sunwashed Paper', 'yellow faded print', {'saturation':-51,'temperature':19,'blacks':39,'blue':[[0,.05],[.43,.37],[1,.82]],'highlights':-15}),
  LookDefinition('cyanotype', vintage, 'Cyanotype', 'blueprint alternative process', {'mono':[21,58,21],'red':[[0,0],[.48,.17],[1,.98]],'blue':[[0,.18],[.43,.64],[1,1]],'contrast':18}),
  LookDefinition('salt', vintage, 'Salt Print', 'brown silver matte', {'mono':[49,42,9],'blacks':20,'highlights':-27,'red':[[0,.11],[.37,.45],[1,1]],'blue':[[0,.08],[.48,.42],[1,.95]],'grain':33}),
  LookDefinition('cherry', vintage, 'Cherry Soda', 'retro pink print', {'saturation':-33,'red':[[0,.17],[.5,.61],[1,1]],'tint':15,'grain':18,'vignette':24}),
  LookDefinition('jade', vintage, 'Jade Glass', 'green toned print', {'mono':[15,75,10],'green':[[0,.075],[.4,.5],[1,.98]],'blue':[[0,.04],[.52,.53],[1,.87]],'vignette':17}),
  LookDefinition('toy', vintage, 'Plastic Lens', 'lo fi toy camera', {'vignette':69,'saturation':26,'contrast':22,'blacks':12,'clarity':-24,'grain':24,'hue':[0,-10,0,27,0,-19,0,0]}),
];
// dart format on
