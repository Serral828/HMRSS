import { textToSpeech } from '@kit.CoreSpeechKit';
import type { BusinessError } from '@ohos.base';

const TTS_SEGMENT_CHAR_LIMIT: number = 600;
const TTS_SEGMENT_SEARCH_WINDOW: number = 180;
const TTS_BREAK_CHARACTERS: string = '\n。！？!?；;：:,，';
const TTS_ENGINE_STYLE: string = 'interaction-broadcast';
const TTS_ENGINE_LOCALE: string = 'CN';
const TTS_ENGINE_NAME: string = 'HMRSSArticleReader';

class InternalTtsEngineListener implements textToSpeech.SpeakListener {
  private readonly owner: TextToSpeechService;

  constructor(owner: TextToSpeechService) {
    this.owner = owner;
  }

  onStart(_requestId: string, _response: textToSpeech.StartResponse): void {
  }

  onComplete(requestId: string, _response: textToSpeech.CompleteResponse): void {
    this.owner.handleComplete(requestId);
  }

  onStop(requestId: string, _response: textToSpeech.StopResponse): void {
    this.owner.handleStop(requestId);
  }

  onError(requestId: string, errorCode: number, errorMessage: string): void {
    this.owner.handleError(requestId, errorCode, errorMessage);
  }
}

export class TextToSpeechService {
  private engine: textToSpeech.TextToSpeechEngine | null = null;
  private initTask: Promise<void> | null = null;
  private queuedSegments: string[] = [];
  private currentSegmentIndex: number = 0;
  private currentRequestId: string = '';
  private speaking: boolean = false;
  private requestSerial: number = 0;
  private playbackResolve: ((completed: boolean) => void) | null = null;
  private playbackReject: ((error: Error) => void) | null = null;

  isSpeaking(): boolean {
    return this.speaking;
  }

  async speakArticleText(text: string): Promise<boolean> {
    const normalizedText: string = normalizeSpeechText(text);
    if (!normalizedText.length) {
      throw new Error('当前没有可朗读的正文内容');
    }

    const nextSegments: string[] = splitSpeechText(normalizedText);
    if (nextSegments.length === 0) {
      throw new Error('当前没有可朗读的正文内容');
    }

    await this.ensureEngineReady();
    this.finishPlayback(false);

    this.queuedSegments = nextSegments;
    this.currentSegmentIndex = 0;
    this.speaking = true;
    const playbackPromise: Promise<boolean> = new Promise<boolean>((resolve: (completed: boolean) => void, reject: (error: Error) => void) => {
      this.playbackResolve = resolve;
      this.playbackReject = reject;
    });

    this.speakCurrentSegment();
    return playbackPromise;
  }

  stop(): void {
    this.speaking = false;
    if (this.engine !== null) {
      try {
        this.engine.stop();
        return;
      } catch (error) {
      }
    }
    this.finishPlayback(false);
  }

  release(): void {
    this.finishPlayback(false);
    if (this.engine !== null) {
      try {
        this.engine.shutdown();
      } catch (error) {
      }
      this.engine = null;
    }
  }

  handleComplete(requestId: string): void {
    if (!this.speaking) {
      this.finishPlayback(false);
      return;
    }

    if (!this.isCurrentRequest(requestId)) {
      return;
    }

    this.currentSegmentIndex += 1;
    if (this.currentSegmentIndex >= this.queuedSegments.length) {
      this.finishPlayback(true);
      return;
    }

    this.speakCurrentSegment();
  }

  handleStop(requestId: string): void {
    if (this.speaking && !this.isCurrentRequest(requestId)) {
      return;
    }
    this.finishPlayback(false);
  }

  handleError(requestId: string, errorCode: number, errorMessage: string): void {
    if (errorCode === 1002300005 || errorCode === 1002300007) {
      this.resetEngine();
    }
    const normalizedMessage: string = buildSpeechErrorMessage(requestId, errorCode, errorMessage, '系统朗读失败');
    this.failPlayback(new Error(normalizedMessage));
  }

  private async ensureEngineReady(): Promise<void> {
    if (this.engine !== null) {
      return;
    }

    if (this.initTask !== null) {
      await this.initTask;
      return;
    }

    const nextInitTask: Promise<void> = (async () => {
      try {
        const createEngineParams: textToSpeech.CreateEngineParams = {
          language: 'zh-CN',
          person: 0,
          online: 1,
          extraParams: {
            style: TTS_ENGINE_STYLE,
            locate: TTS_ENGINE_LOCALE,
            name: TTS_ENGINE_NAME
          }
        };
        const engineInstance: textToSpeech.TextToSpeechEngine = await this.createEngineByCallback(createEngineParams);
        const listenerInstance: textToSpeech.SpeakListener = new InternalTtsEngineListener(this);
        engineInstance.setListener(listenerInstance);
        this.engine = engineInstance;
      } catch (error) {
        this.engine = null;
        throw new Error(buildBusinessErrorMessage(error as BusinessError, '系统朗读引擎初始化失败'));
      } finally {
        this.initTask = null;
      }
    })();
    this.initTask = nextInitTask;

    await nextInitTask;
  }

  private speakCurrentSegment(): void {
    if (!this.speaking || this.engine === null) {
      this.finishPlayback(false);
      return;
    }

    const segment: string = this.queuedSegments[this.currentSegmentIndex].trim();
    if (!segment.length) {
      this.handleComplete(this.currentRequestId);
      return;
    }

    try {
      const requestId: string = this.buildRequestId();
      this.currentRequestId = requestId;
      const speakParams: textToSpeech.SpeakParams = {
        requestId: requestId
      };
      this.engine.speak(segment, speakParams);
    } catch (error) {
      this.failPlayback(new Error(buildBusinessErrorMessage(error as BusinessError, '系统朗读调用失败')));
    }
  }

  private finishPlayback(completed: boolean): void {
    this.queuedSegments = [];
    this.currentSegmentIndex = 0;
    this.currentRequestId = '';
    this.speaking = false;

    if (this.playbackResolve !== null) {
      this.playbackResolve(completed);
    }

    this.playbackResolve = null;
    this.playbackReject = null;
  }

  private failPlayback(error: Error): void {
    this.queuedSegments = [];
    this.currentSegmentIndex = 0;
    this.currentRequestId = '';
    this.speaking = false;

    if (this.playbackReject !== null) {
      this.playbackReject(error);
    }

    this.playbackResolve = null;
    this.playbackReject = null;
  }

  private createEngineByCallback(params: textToSpeech.CreateEngineParams): Promise<textToSpeech.TextToSpeechEngine> {
    return new Promise((resolve: (engine: textToSpeech.TextToSpeechEngine) => void, reject: (error: Error) => void) => {
      try {
        textToSpeech.createEngine(
          params,
          (err: BusinessError, engineInstance: textToSpeech.TextToSpeechEngine) => {
            if (err) {
              reject(new Error(buildBusinessErrorMessage(err, '系统朗读引擎初始化失败')));
              return;
            }
            resolve(engineInstance);
          }
        );
      } catch (error) {
        reject(new Error(buildBusinessErrorMessage(error as BusinessError, '系统朗读引擎初始化失败')));
      }
    });
  }

  private buildRequestId(): string {
    this.requestSerial += 1;
    return `hmrss_tts_${Date.now()}_${this.requestSerial}_${this.currentSegmentIndex}`;
  }

  private isCurrentRequest(requestId: string): boolean {
    return requestId.length === 0 || this.currentRequestId.length === 0 || requestId === this.currentRequestId;
  }

  private resetEngine(): void {
    if (this.engine !== null) {
      try {
        this.engine.shutdown();
      } catch (error) {
      }
      this.engine = null;
    }
  }
}

function normalizeSpeechText(value: string): string {
  let normalized: string = value.replace(/\r/g, '');
  normalized = normalized.replace(/\u00A0/g, ' ');
  normalized = normalized.replace(/\t/g, ' ');
  normalized = normalized.replace(/[ ]{2,}/g, ' ');
  normalized = normalized.replace(/\n{3,}/g, '\n\n');
  return normalized.trim();
}

function buildBusinessErrorMessage(error: BusinessError, fallback: string): string {
  const codeText: string = `${error.code}`;
  const messageText: string = error.message.trim().length > 0 ? error.message.trim() : fallback;
  return `${messageText}（错误码：${codeText}）`;
}

function buildSpeechErrorMessage(requestId: string, errorCode: number, errorMessage: string, fallback: string): string {
  const messageText: string = errorMessage.trim().length > 0 ? errorMessage.trim() : fallback;
  const requestSuffix: string = requestId.trim().length > 0 ? `，请求：${requestId}` : '';
  return `${messageText}（错误码：${errorCode}${requestSuffix}）`;
}

function splitSpeechText(text: string): string[] {
  const segments: string[] = [];
  let startIndex: number = 0;

  while (startIndex < text.length) {
    let endIndex: number = Math.min(startIndex + TTS_SEGMENT_CHAR_LIMIT, text.length);
    if (endIndex < text.length) {
      const searchStart: number = Math.max(startIndex + Math.floor(TTS_SEGMENT_CHAR_LIMIT * 0.6), endIndex - TTS_SEGMENT_SEARCH_WINDOW);
      for (let index: number = endIndex - 1; index >= searchStart; index -= 1) {
        if (isSpeechBreakCharacter(text.charAt(index))) {
          endIndex = index + 1;
          break;
        }
      }
    }

    const segment: string = text.slice(startIndex, endIndex).trim();
    if (segment.length > 0) {
      segments.push(segment);
    }
    startIndex = endIndex;
  }

  return segments;
}

function isSpeechBreakCharacter(character: string): boolean {
  return TTS_BREAK_CHARACTERS.indexOf(character) >= 0;
}
