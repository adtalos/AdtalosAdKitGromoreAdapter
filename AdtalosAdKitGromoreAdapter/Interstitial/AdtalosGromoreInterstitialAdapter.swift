//
//  AdtalosGromoreInterstitialAdapter.swift
//  AdtalosAdKitGromoreAdapter
//
//  Created by 赵言 on 2026/4/10.
//

import AdtalosAdKit
import BUAdSDK
import Foundation
import UIKit

@objc(AdtalosGromoreInterstitialAdapter)
public final class AdtalosGromoreInterstitialAdapter: NSObject, BUMCustomInterstitialAdapter {
  public var bridge: (any BUMCustomInterstitialAdapterBridge)?

  private var interstitialAd: InterstitialAd?
  @MainActor private var isClientBidding = false
  @MainActor private var didSendWinNotice = false
  private let interstitialDelegate = AdtalosGromoreInterstitialDelegate()

  public required override init() {
    super.init()
    bindDelegate()
  }

  public func enablePreloadWhenCurrentIsDisplay() -> Bool {
    false
  }

  public func mediatedAdStatus() -> BUMMediatedAdStatus {
    let loaded = interstitialAd?.isLoaded ?? false
    return BUMMediatedAdStatus(
      isReady: loaded ? .sure : .deny,
      unexpired: loaded ? .sure : .deny,
      valid: loaded ? .sure : .deny)
  }

  /// 启动加载前重置本轮的竞胜上报标记，确保上轮的上报结果不影响新广告。
  public func loadInterstitialAd(
    withSlotID slotID: String, andSize size: CGSize, parameter: [AnyHashable: Any]
  ) {
    let ad = InterstitialAd(unitID: slotID)
    ad.shakeEnabled = AdtalosGromoreAdapterUtils.shakeEnabled(from: parameter)
    self.interstitialAd = ad
    ad.listener = interstitialDelegate
    ad.videoListener = interstitialDelegate
    ad.autoRetry = 0
    AdtalosGromoreAdapterUtils.reportGromoreEvent(.gromoreLoad, ad: ad)
    let isClientBidding = AdtalosGromoreAdapterUtils.isClientBidding(parameter)
    DispatchQueue.main.async { [weak self] in
      guard let self, self.interstitialAd === ad else { return }
      self.isClientBidding = isClientBidding
      self.didSendWinNotice = false
      ad.load()
    }
  }

  public func showAd(
    fromRootViewController viewController: UIViewController, parameter: [AnyHashable: Any]
  ) -> Bool {
    guard let ad = interstitialAd else {
      DispatchQueue.main.async { [weak self] in
        self?.reportShowFailure()
      }
      return false
    }

    DispatchQueue.main.async { [weak self] in
      guard let self, self.interstitialAd === ad else { return }
      if self.isClientBidding && !self.didSendWinNotice {
        self.didSendWinNotice = ad.sendWinNotice()
      }
      if !ad.show() {
        self.reportShowFailure()
      }
    }
    return true
  }

  private func reportShowFailure() {
    let error = AdtalosGromoreAdapterUtils.makeError("Interstitial not ready", code: -1001)
    bridge?.interstitialAdDidShowFailed?(self, error: error)
  }

  /// 竞价回调和展示共用主线程上的去重标记，排队期间被替换的广告不再处理该回调。
  public func didReceive(_ result: BUMMediaBidResult) {
    guard let ad = interstitialAd else { return }
    let win = result.win
    let winnerPrice = Int64(result.winnerPrice)
    DispatchQueue.main.async { [weak self] in
      guard let self, self.interstitialAd === ad else { return }
      if win {
        guard !self.didSendWinNotice else { return }
        self.didSendWinNotice = AdtalosGromoreAdapterUtils.applyBidResult(
          win: true, winnerPrice: winnerPrice, to: ad)
        return
      }
      AdtalosGromoreAdapterUtils.applyBidResult(win: win, winnerPrice: winnerPrice, to: ad)
    }
  }

  deinit {
    let interstitialAd = self.interstitialAd
    let interstitialDelegate = self.interstitialDelegate
    DispatchQueue.main.async {
      interstitialAd?.listener = nil
      interstitialAd?.videoListener = nil
      AdtalosGromoreAdapterUtils.reportGromoreEvent(.gromoreDestroy, ad: interstitialAd)
      interstitialAd?.destroy()
      interstitialDelegate.didLoad = nil
      interstitialDelegate.didFailToLoad = nil
      interstitialDelegate.didVisible = nil
      interstitialDelegate.didClick = nil
      interstitialDelegate.didClose = nil
    }
  }

  private func bindDelegate() {
    interstitialDelegate.didLoad = { [weak self] in
      DispatchQueue.main.async { [weak self] in
        guard let self, let ad = self.interstitialAd else { return }
        let ext = AdtalosGromoreAdapterUtils.ecpmExt(fromPrice: ad.price)
        self.bridge?.interstitialAd?(self, didLoadWithExt: ext)
      }
    }

    interstitialDelegate.didFailToLoad = { [weak self] in
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        let error = AdtalosGromoreAdapterUtils.makeError("Interstitial load failed", code: -1001)
        self.bridge?.interstitialAd?(self, didLoadFailWithError: error, ext: [:])
      }
    }

    interstitialDelegate.didVisible = { [weak self] in
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        AdtalosGromoreAdapterUtils.reportGromoreEvent(.gromoreShow, ad: self.interstitialAd)
        self.bridge?.interstitialAdDidVisible?(self)
      }
    }

    interstitialDelegate.didClick = { [weak self] in
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.bridge?.interstitialAdDidClick?(self)
      }
    }

    interstitialDelegate.didClose = { [weak self] in
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.bridge?.interstitialAdDidClose?(self)
      }
    }
  }
}
