# Room instantiates the generated WorkManager database by reflection at startup.
-keep,allowoptimization class androidx.work.impl.WorkDatabase_Impl {
    public <init>();
}
