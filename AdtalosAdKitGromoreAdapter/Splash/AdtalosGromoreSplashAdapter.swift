//
//  AdtalosGromoreSplashAdapter.swift
//  AdtalosAdKitGromoreAdapter
//
//  Created by 赵言 on 2026/4/10.
//

import AdtalosAdKit
import BUAdSDK
import Foundation
import UIKit

@objc(AdtalosGromoreSplashAdapter)
public final class AdtalosGromoreSplashAdapter: NSObject, BUMCustomSplashAdapter {
  public var bridge: (any BUMCustomSplashAdapterBridge & BUMCustomSplashAdapterCardViewBridge)?

  private let splashDelegate = AdtalosGromoreSplashDelegate()
  private var splashAd: SplashAd?
  @MainActor private var isClientBidding = false
  @MainActor private var didSendWinNotice = false
  private var bottomView: UIView?

  public required override init() {
    super.init()
    bindDelegate()
  }

  public func enablePreloadWhenCurrentIsDisplay() -> Bool {
    false
  }

  public func mediatedAdStatus() -> BUMMediatedAdStatus {
    let loaded = splashAd?.isLoaded ?? false
    return BUMMediatedAdStatus(
      isReady: loaded ? .sure : .deny,
      unexpired: loaded ? .sure : .deny,
      valid: loaded ? .sure : .deny)
  }

  /// 启动加载前重置本轮的竞胜上报标记，确保上轮的上报结果不影响新广告。
  public func loadSplashAd(withSlotID slotID: String, andParameter parameter: [AnyHashable: Any]) {
    bottomView = parameter[BUMAdLoadingParamSPCustomBottomView] as? UIView

    let ad = SplashAd(unitID: slotID)
    ad.shakeEnabled = AdtalosGromoreAdapterUtils.shakeEnabled(from: parameter)
    ad.listener = self.splashDelegate
    ad.autoRetry = 0
    self.splashAd = ad

    AdtalosGromoreAdapterUtils.reportGromoreEvent(.gromoreLoad, ad: splashAd)

    let isClientBidding = AdtalosGromoreAdapterUtils.isClientBidding(parameter)
    DispatchQueue.main.async { [weak self] in
      guard let self, self.splashAd === ad else { return }
      self.isClientBidding = isClientBidding
      self.didSendWinNotice = false
      ad.load()
    }
  }

  /// 客户端竞价尚未上报竞胜时，先用信移报价补报，再展示素材。
  public func showSplashAd(in window: UIWindow, parameter: [AnyHashable: Any]) {
    guard let ad = splashAd else {
      DispatchQueue.main.async { [weak self] in
        self?.reportShowFailure()
      }
      return
    }

    DispatchQueue.main.async { [weak self, weak window, weak bottomView] in
      guard let self, self.splashAd === ad else { return }
      if self.isClientBidding && !self.didSendWinNotice {
        self.didSendWinNotice = ad.sendWinNotice()
      }
      // GroMore 的 Adapter 接口传入 Window；实际广告展示统一落到 Window 的根控制器。
      guard let window = window, let viewController = window.rootViewController else {
        // 没有根控制器时由广告对象自行处理当前控制器展示。
        if !ad.show() {
          self.reportShowFailure()
        }
        return
      }
      if let bottomView = bottomView {
        // 自定义底部 View 与广告使用同一 VC 容器，保持完整的模态层级关系。
        let size =
          bottomView.bounds.size == .zero ? CGSize(width: window.bounds.width, height: 0)
          : bottomView.bounds.size
        bottomView.frame = CGRect(
          x: 0,
          y: viewController.view.bounds.height - size.height,
          width: window.bounds.width,
          height: size.height
        )
        // 通过 VC 展示后，落地页 present 时可以位于开屏广告之上。
        guard ad.show(viewController: viewController, frame: CGRect(
          x: 0,
          y: 0,
          width: window.bounds.width,
          height: viewController.view.bounds.height - bottomView.frame.height
        )) else {
          self.reportShowFailure()
          return
        }
        viewController.view.addSubview(bottomView)
        self.bottomView = bottomView
      } else if !ad.show() {
        self.reportShowFailure()
      }
    }
  }

  private func reportShowFailure() {
    let error = AdtalosGromoreAdapterUtils.makeError("Splash not ready", code: -3001)
    bridge?.splashAdDidShowFailed?(self, error: error)
  }

  public func dismissSplashAd() {
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      let ad = self.splashAd
      AdtalosGromoreAdapterUtils.reportGromoreEvent(.gromoreDestroy, ad: ad)
      ad?.destroy()
      self.bottomView?.removeFromSuperview()
      self.bottomView = nil
    }
  }

  /// 竞价回调和展示共用主线程上的去重标记，排队期间被替换的广告不再处理该回调。
  public func didReceive(_ result: BUMMediaBidResult) {
    guard let ad = splashAd else { return }
    let win = result.win
    let winnerPrice = Int64(result.winnerPrice)
    DispatchQueue.main.async { [weak self] in
      guard let self, self.splashAd === ad else { return }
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
    let splashAd = self.splashAd
    let bottomView = self.bottomView
    let splashDelegate = self.splashDelegate
    DispatchQueue.main.async {
      splashAd?.listener = nil
      AdtalosGromoreAdapterUtils.reportGromoreEvent(.gromoreDestroy, ad: splashAd)
      splashAd?.destroy()
      bottomView?.removeFromSuperview()

      splashDelegate.didLoad = nil
      splashDelegate.didFailToLoad = nil
      splashDelegate.didShow = nil
      splashDelegate.didClick = nil
      splashDelegate.didLeaveApplication = nil
      splashDelegate.didClose = nil
    }
  }

  private func bindDelegate() {
    splashDelegate.didLoad = { [weak self] in
      DispatchQueue.main.async { [weak self] in
        guard let self, let ad = self.splashAd else { return }
        let ext = AdtalosGromoreAdapterUtils.ecpmExt(fromPrice: ad.price)
        self.bridge?.splashAd?(self, didLoadWithExt: ext)
      }
    }

    splashDelegate.didFailToLoad = { [weak self] in
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        let error = AdtalosGromoreAdapterUtils.makeError("Splash load failed", code: -3001)
        self.bridge?.splashAd?(self, didLoadFailWithError: error, ext: [:])
      }
    }

    splashDelegate.didShow = { [weak self] in
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        AdtalosGromoreAdapterUtils.reportGromoreEvent(.gromoreShow, ad: self.splashAd)
        self.bridge?.splashAdWillVisible?(self)
      }
    }

    splashDelegate.didClick = { [weak self] in
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.bridge?.splashAdDidClick?(self)
      }
    }

    splashDelegate.didLeaveApplication = { [weak self] in
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.bridge?.splashAdWillPresentFullScreenModal?(self)
      }
    }

    splashDelegate.didClose = { [weak self] in
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.bottomView?.removeFromSuperview()
        self.bottomView = nil
        self.bridge?.splashAdDidClose?(self)
      }
    }
  }
}
