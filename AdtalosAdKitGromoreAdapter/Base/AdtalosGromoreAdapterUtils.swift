//
//  AdtalosGromoreAdapterUtils.swift
//  AdtalosAdKitGromoreAdapter
//
//  Created by 赵言 on 2026/4/10.
//

import AdtalosAdKit
import BUAdSDK
import Foundation

/// Gromore 适配器事件码，避免直接依赖 AdtalosAdKit.EventType 中的 gromore 段。
enum GromoreAdapterEvent: Int32 {
  case gromoreInit = 430
  case gromoreLoad = 431
  case gromoreShow = 432
  case gromoreDestroy = 433
}

enum AdtalosGromoreAdapterUtils {
  static let adapterSDKVersion: String = "1.0.6"

  // Adtalos 自定义配置字段，非 GroMore SDK 官方常量。
  private static let shakeEnabledKey = "adtalos_shake_enabled"

  static func shakeEnabled(from parameter: [AnyHashable: Any]?) -> Bool {
    // true 仅允许 Adtalos 广告素材配置的摇一摇生效，不会强制开启未下发的交互。
    return boolValue(from: parameter?[shakeEnabledKey])
      ?? boolValue(from: BUAdSDKConfiguration.configuration().mediation.extraData?[shakeEnabledKey])
      ?? backendBoolValue(
        from: parameter?[BUMAdLoadingParamCustomJson] as? String, key: shakeEnabledKey)
      ?? true
  }

  static func backendBoolValue(from customJSON: String?, key: String) -> Bool? {
    guard let customJSON, !customJSON.isEmpty else { return nil }
    do {
      let config = try JSONSerialization.jsonObject(with: Data(customJSON.utf8)) as? [String: Any]
      return boolValue(from: config?[key])
    } catch {
      return nil
    }
  }

  private static func boolValue(from value: Any?) -> Bool? {
    guard let value else { return nil }
    if let number = value as? NSNumber {
      return number.compare(0) != .orderedSame
    }
    if let string = value as? String {
      return string != "false" && string != "0"
    }
    return true
  }

  static func ecpmExt(fromPrice price: Int64) -> [String: Any] {
    [
      BUMMediaAdLoadingExtECPM: String(max(0, price))
    ]
  }

  static func makeError(_ message: String, code: Int) -> NSError {
    NSError(
      domain: "com.adtalos.gromoreAdapter",
      code: code,
      userInfo: [NSLocalizedDescriptionKey: message]
    )
  }

  /// 以当前广告源的加载参数判断是否需要在展示前补报客户端竞胜。
  static func isClientBidding(_ parameter: [AnyHashable: Any]) -> Bool {
    let biddingType = parameter[BUMAdLoadingParamBiddingType] as? NSNumber
    return biddingType?.intValue == BUMBiddingType.client.rawValue
  }

  /// 返回 SDK 是否接受本次竞价通知。竞胜价为非正数时使用信移报价。
  @discardableResult
  static func applyBidResult(win: Bool, winnerPrice: Int64, to ad: BaseAd?) -> Bool {
    guard let ad else { return false }
    if win {
      return winnerPrice > 0 ? ad.sendWinNotice(winnerPrice) : ad.sendWinNotice()
    }
    return ad.sendLossNotice(.priceLowFilter)
  }

  // MARK: - Gromore mediation event reporting

  static func reportGromoreEvent(_ eventType: GromoreAdapterEvent, ad: BaseAd?) {
    DispatchQueue.main.async {
      EventReporter.apply(
        eventType: eventType.rawValue,
        adToken: ad?.unitID ?? "",
        eventID: ad?.adResponseEventID ?? "",
        requestID: ad?.adResponseRequestID ?? ""
      )
    }
  }
}
