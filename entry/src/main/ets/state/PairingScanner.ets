// Launches the system QR scanner (@kit.ScanKit) for Kettu pairing links.

import { scanBarcode, scanCore } from '@kit.ScanKit';
import { common } from '@kit.AbilityKit';

export function canScanQr(): boolean {
  return canIUse('SystemCapability.Multimedia.Scan.ScanBarcode');
}

/** Returns the scanned text, or null when cancelled or no camera is available. */
export async function scanPairingQr(context: common.Context | undefined): Promise<string | null> {
  if (context === undefined) {
    return null;
  }
  if (canIUse('SystemCapability.Multimedia.Scan.ScanBarcode')) {
    try {
      const options: scanBarcode.ScanOptions = {
        scanTypes: [scanCore.ScanType.QR_CODE],
        enableMultiMode: false,
        enableAlbum: true,
      };
      const result = await scanBarcode.startScanForResult(context, options);
      if (result.originalValue && result.originalValue.length > 0) {
        return result.originalValue;
      }
    } catch {
      // User cancelled or the simulator lacks a camera; pasting the link remains available.
    }
  }
  return null;
}
