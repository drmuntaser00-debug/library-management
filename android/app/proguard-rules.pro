# kotlinx.coroutines (from the notifications/Appwrite plugins) refers to an
# optional Netty BlockHound hook that isn't shipped on Android.
-dontwarn io.netty.util.internal.Hidden$NettyBlockHoundIntegration
-dontwarn reactor.blockhound.integration.BlockHoundIntegration
