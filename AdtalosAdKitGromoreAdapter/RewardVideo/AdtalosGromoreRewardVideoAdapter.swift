//
//  AdtalosGromoreRewardVideoAdapter.swift
//  AdtalosAdKitGromoreAdapter
//
//  Created by 赵言 on 2026/4/10.
//

import AdtalosAdKit
import BUAdSDK
import Foundation
import UIKit

@objc(AdtalosGromoreRewardVideoAdapter)
public final class AdtalosGromoreRewardVideoAdapter: NSObject, BUMCustomRewardedVideoAdapter {
  public var bridge: (any BUMCustomRewardedVideoAdapterBridge)?

  private var rewardVideoAd: RewardVideoAd?
  @MainActor private var isClientBidding = false
  @MainActor private var didSendWinNotice = false
  private let rewardVideoDelegate = AdtalosGromoreRewardVideoDelegate()

  public required override init() {
    super.init()
    bindDelegate()
  }

  public func enablePreloadWhenCurrentIsDisplay() -> Bool {
    false
  }

  public func mediatedAdStatus() -> BUMMediatedAdStatus {
    let loaded = rewardVideoAd?.isLoaded ?? false
    return BUMMediatedAdStatus(
      isReady: loaded ? .sure : .deny,
      unexpired: loaded ? .sure : .deny,
      valid: loaded ? .sure : .deny)
  }

  /// 启动加载前重置本轮的竞胜上报标记，确保上轮的上报结果不影响新广告。
  public func loadRewardedVideoAd(
    withSlotID slotID: String, andParameter parameter: [AnyHashable: Any]
  ) {
    let ad = RewardVideoAd(unitID: slotID)
    ad.shakeEnabled = AdtalosGromoreAdapterUtils.shakeEnabled(from: parameter)
    self.rewardVideoAd = ad
    ad.listener = rewardVideoDelegate
    ad.videoListener = rewardVideoDelegate
    ad.autoRetry = 0
    AdtalosGromoreAdapterUtils.reportGromoreEvent(.gromoreLoad, ad: ad)
    let isClientBidding = AdtalosGromoreAdapterUtils.isClientBidding(parameter)
    DispatchQueue.main.async { [weak self] in
      guard let self, self.rewardVideoAd === ad else { return }
      self.isClientBidding = isClientBidding
      self.didSendWinNotice = false
      ad.load()
    }
  }

  /// 客户端竞价尚未上报竞胜时，先用信移报价补报，再展示素材。
  public func showAd(
    fromRootViewController viewController: UIViewController, parameter: [AnyHashable: Any]
  ) -> Bool {
    guard let ad = rewardVideoAd else {
      DispatchQueue.main.async { [weak self] in
        self?.reportShowFailure()
      }
      return false
    }

    DispatchQueue.main.async { [weak self] in
      guard let self, self.rewardVideoAd === ad else { return }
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
    let error = AdtalosGromoreAdapterUtils.makeError("Reward video not ready", code: -2001)
    bridge?.rewardedVideoAdDidShowFailed?(self, error: error)
  }

  /// 竞价回调和展示共用主线程上的去重标记，排队期间被替换的广告不再处理该回调。
  public func didReceive(_ result: BUMMediaBidResult) {
    guard let ad = rewardVideoAd else { return }
    let win = result.win
    let winnerPrice = Int64(result.winnerPrice)
    DispatchQueue.main.async { [weak self] in
      guard let self, self.rewardVideoAd === ad else { return }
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
    let rewardVideoAd = self.rewardVideoAd
    let rewardVideoDelegate = self.rewardVideoDelegate
    DispatchQueue.main.async {
      rewardVideoAd?.listener = nil
      rewardVideoAd?.videoListener = nil
      AdtalosGromoreAdapterUtils.reportGromoreEvent(.gromoreDestroy, ad: rewardVideoAd)
      rewardVideoAd?.destroy()
      rewardVideoDelegate.didLoad = nil
      rewardVideoDelegate.didFailToLoad = nil
      rewardVideoDelegate.didVisible = nil
      rewardVideoDelegate.didClick = nil
      rewardVideoDelegate.didClose = nil
      rewardVideoDelegate.didRewarded = nil
      rewardVideoDelegate.didPlayFinish = nil
      rewardVideoDelegate.didVideoError = nil
    }
  }

  private func bindDelegate() {
    rewardVideoDelegate.didLoad = { [weak self] in
      DispatchQueue.main.async { [weak self] in
        guard let self, let ad = self.rewardVideoAd else { return }
        let ext = AdtalosGromoreAdapterUtils.ecpmExt(fromPrice: ad.price)
        self.bridge?.rewardedVideoAd?(self, didLoadWithExt: ext)
      }
    }

    rewardVideoDelegate.didFailToLoad = { [weak self] in
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        let error = AdtalosGromoreAdapterUtils.makeError("Reward video load failed", code: -2001)
        self.bridge?.rewardedVideoAd?(self, didLoadFailWithError: error, ext: [:])
      }
    }

    rewardVideoDelegate.didVisible = { [weak self] in
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        AdtalosGromoreAdapterUtils.reportGromoreEvent(.gromoreShow, ad: self.rewardVideoAd)
        self.bridge?.rewardedVideoAdDidVisible?(self)
      }
    }

    rewardVideoDelegate.didClick = { [weak self] in
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.bridge?.rewardedVideoAdDidClick?(self)
      }
    }

    rewardVideoDelegate.didClose = { [weak self] in
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.bridge?.rewardedVideoAdDidClose?(self)
      }
    }

    rewardVideoDelegate.didRewarded = { [weak self] data in
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.bridge?.rewardedVideoAd?(
          self,
          didServerRewardSuccessWithInfo: { info in
            if !data.isEmpty {
              info.rewardName = data
            }
            info.verify = true
          })
      }
    }

    rewardVideoDelegate.didPlayFinish = { [weak self] in
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.bridge?.rewardedVideoAd?(self, didPlayFinishWithError: nil)
      }
    }

    rewardVideoDelegate.didVideoError = { [weak self] in
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        let error = AdtalosGromoreAdapterUtils.makeError(
          "Reward video playback failed", code: -2002)
        self.bridge?.rewardedVideoAd?(self, didPlayFinishWithError: error)
      }
    }
  }
}
