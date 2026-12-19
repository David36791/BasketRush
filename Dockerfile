FROM containers.intersystems.com/intersystems/supplychainorchestrator-community:2026.1-1.7.3

USER root
RUN mkdir -p /external /workbench-credentials \
    && chown irisowner:irisowner /external /workbench-credentials \
    && chmod 700 /workbench-credentials \
    && chmod u+w /usr/irissys/csp/SC

COPY src/BasketRush/ /opt/basketrush/classes/
COPY supplier-targets.json /opt/basketrush/supplier-targets.json
COPY dataset/ /opt/basketrush/dataset/
COPY scripts/import_dataset.py /opt/basketrush/scripts/import_dataset.py
COPY scripts/setup_workbench_dashboard.py /opt/basketrush/scripts/setup_workbench_dashboard.py
COPY scripts/iris.script /opt/basketrush/iris.script
COPY --chmod=755 scripts/docker-entrypoint.sh /usr/local/bin/basketrush-entrypoint
COPY web/ /basketrush-web/
RUN python3 /opt/basketrush/scripts/import_dataset.py --stage /opt/basketrush/import

USER irisowner
ENTRYPOINT ["/tini", "--", "/usr/local/bin/basketrush-entrypoint"]
