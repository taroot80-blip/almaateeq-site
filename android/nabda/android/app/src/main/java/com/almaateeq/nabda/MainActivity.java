package com.almaateeq.nabda;

import android.os.Bundle;
import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {
    @Override
    public void onCreate(Bundle savedInstanceState) {
        registerPlugin(BillingPlugin.class);
        registerPlugin(NabdaPlugin.class);
        super.onCreate(savedInstanceState);
        InAppUpdates.attach(this);
    }
}
