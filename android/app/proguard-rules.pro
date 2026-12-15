# libtorrent4j（磁力链接边下边播）：SWIG 生成的 JNI 绑定由原生代码按类名和方法名回调
# （例如 libtorrent_jni 的 SwigDirector_* 静态方法），R8 看不到这些调用，会把它们删掉或改名，
# 加载原生库时就会失败。整个包原样保留。
-keep class org.libtorrent4j.** { *; }
