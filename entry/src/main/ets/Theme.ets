export const THEME_MODE_LIGHT: string = 'light';
export const THEME_MODE_DARK: string = 'dark';
export const THEME_MODE_AUTO: string = 'auto';

export class ThemePalette {
  pageBackground: string = '';
  cardBackground: string = '';
  softBackground: string = '';
  borderColor: string = '';
  textPrimary: string = '';
  textSecondary: string = '';
  accent: string = '';
  accentSoft: string = '';
  danger: string = '';
}

export function resolveThemeMode(themeMode: string): string {
  if (themeMode === THEME_MODE_DARK) {
    return THEME_MODE_DARK;
  }

  if (themeMode === THEME_MODE_AUTO) {
    const hour: number = new Date().getHours();
    if (hour >= 19 || hour < 7) {
      return THEME_MODE_DARK;
    }
  }

  return THEME_MODE_LIGHT;
}

export function applyThemeMode(themeMode: string): string {
  return resolveThemeMode(themeMode);
}

export function getThemePalette(themeMode: string): ThemePalette {
  const resolvedMode: string = resolveThemeMode(themeMode);
  if (resolvedMode === THEME_MODE_DARK) {
    return buildDarkPalette();
  }
  return buildLightPalette();
}

function buildLightPalette(): ThemePalette {
  const palette: ThemePalette = new ThemePalette();
  palette.pageBackground = '#F6F7F8';
  palette.cardBackground = '#FFFFFF';
  palette.softBackground = '#EEF1F3';
  palette.borderColor = '#D8DDE3';
  palette.textPrimary = '#1D2127';
  palette.textSecondary = '#727A86';
  palette.accent = '#2B3138';
  palette.accentSoft = '#E5E9ED';
  palette.danger = '#A06161';
  return palette;
}

function buildDarkPalette(): ThemePalette {
  const palette: ThemePalette = new ThemePalette();
  palette.pageBackground = '#111418';
  palette.cardBackground = '#1A1F26';
  palette.softBackground = '#222833';
  palette.borderColor = '#2E3642';
  palette.textPrimary = '#F4F6F8';
  palette.textSecondary = '#A2ABB7';
  palette.accent = '#566273';
  palette.accentSoft = '#2A313D';
  palette.danger = '#A87070';
  return palette;
}
