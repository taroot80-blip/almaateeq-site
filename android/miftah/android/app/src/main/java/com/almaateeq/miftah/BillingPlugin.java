package com.almaateeq.miftah;

import com.android.billingclient.api.AcknowledgePurchaseParams;
import com.android.billingclient.api.BillingClient;
import com.android.billingclient.api.BillingClientStateListener;
import com.android.billingclient.api.BillingFlowParams;
import com.android.billingclient.api.BillingResult;
import com.android.billingclient.api.PendingPurchasesParams;
import com.android.billingclient.api.ProductDetails;
import com.android.billingclient.api.Purchase;
import com.android.billingclient.api.PurchasesUpdatedListener;
import com.android.billingclient.api.QueryProductDetailsParams;
import com.android.billingclient.api.QueryPurchasesParams;
import com.getcapacitor.JSArray;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

import java.util.Collections;
import java.util.List;

/**
 * الاشتراك في «مفتاح الإعلانات» عبر Google Play.
 * المنتج: miftah_pro (اشتراك شهري، وفيه عرض السنة الأولى إن وُجد في Play Console).
 * التطبيق لا يقرّر الخطة بنفسه: يرسل الشراء الموقَّع إلى الخادم ليتحقق منه، ثم يؤكده هنا.
 */
@CapacitorPlugin(name = "MiftahBilling")
public class BillingPlugin extends Plugin implements PurchasesUpdatedListener {
    static final String PRODUCT = "miftah_pro";
    private BillingClient client;
    private ProductDetails details;
    private PluginCall pendingBuy;

    @Override
    public void load() {
        client = BillingClient.newBuilder(getContext())
                .setListener(this)
                .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
                .build();
    }

    private interface Ready { void run(); }

    private void connect(PluginCall call, Ready then) {
        if (client.isReady()) { then.run(); return; }
        client.startConnection(new BillingClientStateListener() {
            @Override public void onBillingSetupFinished(BillingResult r) {
                if (r.getResponseCode() == BillingClient.BillingResponseCode.OK) then.run();
                else call.reject("billing_unavailable", String.valueOf(r.getResponseCode()));
            }
            @Override public void onBillingServiceDisconnected() { }
        });
    }

    private void loadDetails(PluginCall call, Ready then) {
        connect(call, () -> {
            QueryProductDetailsParams p = QueryProductDetailsParams.newBuilder()
                    .setProductList(Collections.singletonList(QueryProductDetailsParams.Product.newBuilder()
                            .setProductId(PRODUCT).setProductType(BillingClient.ProductType.SUBS).build()))
                    .build();
            client.queryProductDetailsAsync(p, (r, res) -> {
                List<ProductDetails> list = res == null ? null : res.getProductDetailsList();
                if (r.getResponseCode() != BillingClient.BillingResponseCode.OK || list == null || list.isEmpty()) {
                    call.reject("no_product", String.valueOf(r.getResponseCode())); return;
                }
                details = list.get(0);
                then.run();
            });
        });
    }

    /** العرض الذي يُشترى: الذي فيه أكثر مراحل سعر (أي فيه عرض السنة الأولى)، وإلا السعر العادي. */
    private ProductDetails.SubscriptionOfferDetails bestOffer() {
        List<ProductDetails.SubscriptionOfferDetails> offers = details.getSubscriptionOfferDetails();
        if (offers == null || offers.isEmpty()) return null;
        ProductDetails.SubscriptionOfferDetails best = offers.get(0);
        for (ProductDetails.SubscriptionOfferDetails o : offers)
            if (o.getPricingPhases().getPricingPhaseList().size() > best.getPricingPhases().getPricingPhaseList().size()) best = o;
        return best;
    }

    @PluginMethod
    public void offer(PluginCall call) {
        loadDetails(call, () -> {
            ProductDetails.SubscriptionOfferDetails o = bestOffer();
            if (o == null) { call.reject("no_offer"); return; }
            JSArray phases = new JSArray();
            for (ProductDetails.PricingPhase ph : o.getPricingPhases().getPricingPhaseList()) {
                JSObject j = new JSObject();
                j.put("price", ph.getFormattedPrice());
                j.put("period", ph.getBillingPeriod());
                j.put("cycles", ph.getBillingCycleCount());
                phases.put(j);
            }
            JSObject out = new JSObject();
            out.put("phases", phases);
            call.resolve(out);
        });
    }

    @PluginMethod
    public void subscribe(PluginCall call) {
        String account = call.getString("account");
        if (account == null || account.isEmpty()) { call.reject("no_account"); return; }
        loadDetails(call, () -> {
            ProductDetails.SubscriptionOfferDetails o = bestOffer();
            if (o == null) { call.reject("no_offer"); return; }
            BillingFlowParams params = BillingFlowParams.newBuilder()
                    .setProductDetailsParamsList(Collections.singletonList(BillingFlowParams.ProductDetailsParams.newBuilder()
                            .setProductDetails(details).setOfferToken(o.getOfferToken()).build()))
                    .setObfuscatedAccountId(account)
                    .build();
            pendingBuy = call;
            getActivity().runOnUiThread(() -> {
                BillingResult r = client.launchBillingFlow(getActivity(), params);
                if (r.getResponseCode() != BillingClient.BillingResponseCode.OK && pendingBuy != null) {
                    pendingBuy.reject("launch_failed", String.valueOf(r.getResponseCode())); pendingBuy = null;
                }
            });
        });
    }

    @Override
    public void onPurchasesUpdated(BillingResult r, List<Purchase> purchases) {
        PluginCall call = pendingBuy; pendingBuy = null;
        if (call == null) return;
        int code = r.getResponseCode();
        if (code == BillingClient.BillingResponseCode.USER_CANCELED) { call.reject("cancelled"); return; }
        if (code == BillingClient.BillingResponseCode.ITEM_ALREADY_OWNED) { call.reject("already_owned"); return; }
        if (code != BillingClient.BillingResponseCode.OK || purchases == null) { call.reject("failed", String.valueOf(code)); return; }
        call.resolve(pack(purchases));
    }

    @PluginMethod
    public void restore(PluginCall call) {
        connect(call, () -> client.queryPurchasesAsync(
                QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.SUBS).build(),
                (r, list) -> {
                    if (r.getResponseCode() != BillingClient.BillingResponseCode.OK) { call.reject("failed", String.valueOf(r.getResponseCode())); return; }
                    call.resolve(pack(list));
                }));
    }

    @PluginMethod
    public void acknowledge(PluginCall call) {
        String token = call.getString("token");
        if (token == null) { call.reject("no_token"); return; }
        connect(call, () -> client.acknowledgePurchase(
                AcknowledgePurchaseParams.newBuilder().setPurchaseToken(token).build(),
                r -> { if (r.getResponseCode() == BillingClient.BillingResponseCode.OK) call.resolve(); else call.reject("failed", String.valueOf(r.getResponseCode())); }));
    }

    private JSObject pack(List<Purchase> purchases) {
        JSArray arr = new JSArray();
        for (Purchase p : purchases) {
            if (!p.getProducts().contains(PRODUCT)) continue;
            JSObject j = new JSObject();
            j.put("json", p.getOriginalJson());
            j.put("signature", p.getSignature());
            j.put("token", p.getPurchaseToken());
            j.put("state", p.getPurchaseState());
            j.put("acknowledged", p.isAcknowledged());
            arr.put(j);
        }
        JSObject out = new JSObject();
        out.put("purchases", arr);
        return out;
    }
}
