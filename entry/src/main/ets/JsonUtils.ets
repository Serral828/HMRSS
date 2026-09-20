export function parseJsonObject<T>(rawText: string, fallback: T): T {
  try {
    return JSON.parse(rawText) as T;
  } catch (error) {
    return fallback;
  }
}
