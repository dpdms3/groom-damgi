enum CloudType {
  cumulus,
  stratus,
  cirrus,
  cirrocumulus,
  altocumulus,
  nimbostratus,
  cumulonimbus,
  stratocumulus,
  kelvinHelmholtz,
  shell,
  pouch,
  nightGlow,
  longBand,
  cat,
  puppy,
  rabbit,
  heart,
  dino,
  bear,
  sunset,
  sunrise,
  moonCloud,
  starryNight,
  rainbow,
  snow,
  lightning,
  fog,
  moonHalo,
}

enum CloudDexCategory {
  basic,
  rare,
  special,
  phenomena,
}

class CloudDexEntry {
  const CloudDexEntry({
    required this.type,
    required this.category,
    required this.koreanName,
    required this.label,
    required this.imagePath,
    required this.description,
  });

  final CloudType type;
  final CloudDexCategory category;
  final String koreanName;
  final String label;
  final String imagePath;
  final String description;
}
