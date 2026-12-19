import { LightningElement } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import runScan from '@salesforce/apex/GuestShieldController.runScan';
import runLiveTest from '@salesforce/apex/GuestShieldController.runLiveTest';
import getHistory from '@salesforce/apex/GuestShieldController.history';
import scheduleWeekly from '@salesforce/apex/GuestShieldController.scheduleWeekly';

const SEVERITIES = ['Critical', 'High', 'Medium', 'Low'];

export default class GuestShieldConsole extends LightningElement {
    scan;
    busy = false;
    filter = 'All';
    probe;
    probeSite;
    probeUrl = '';
    history = [];
    historyColumns = [
        { label: 'Scan', fieldName: 'name', initialWidth: 110 },
        { label: 'When', fieldName: 'ranAt', type: 'date', typeAttributes: { month: 'short', day: '2-digit', hour: '2-digit', minute: '2-digit' } },
        { label: 'Run by', fieldName: 'runBy' },
        { label: 'Score', fieldName: 'score', type: 'number', initialWidth: 90 },
        { label: 'Grade', fieldName: 'grade', initialWidth: 80 },
        { label: 'Critical', fieldName: 'critical', type: 'number', initialWidth: 90 },
        { label: 'High', fieldName: 'high', type: 'number', initialWidth: 80 }
    ];

    get scoreBoxClass() {
        const s = this.scan?.score ?? 0;
        return `score-box ${s >= 80 ? 'score-good' : s >= 60 ? 'score-warn' : 'score-bad'}`;
    }
    get tiles() {
        const counts = { Critical: this.scan?.critical, High: this.scan?.high, Medium: this.scan?.medium, Low: this.scan?.low };
        return SEVERITIES.map((sev) => ({
            sev,
            label: sev,
            count: counts[sev] ?? 0,
            className: `tile${this.filter === sev ? ' tile-active' : ''}`
        }));
    }
    get filterLabel() {
        return this.filter === 'All' ? '' : `(${this.filter} only, click again to show all)`;
    }
    get visibleFindings() {
        return (this.scan?.findings ?? [])
            .filter((f) => this.filter === 'All' || f.severity === this.filter)
            .map((f, i) => ({ ...f, key: `${i}-${f.checkCode}`, boxClass: `finding f-${f.severity}`, pillClass: `pill p-${f.severity}` }));
    }
    get hasFindings() {
        return this.visibleFindings.length > 0;
    }
    get siteOptions() {
        return (this.scan?.sites ?? []).map((s) => ({ label: s.label || s.name, value: s.label || s.name }));
    }
    get probeHeadline() {
        if (!this.probe?.ran) {
            return 'Live test did not run';
        }
        return this.probe.publicApiOpen ? 'Open to anonymous GraphQL requests' : 'Closed to anonymous GraphQL requests';
    }
    get probeBoxClass() {
        return `probe ${this.probe?.publicApiOpen ? 'probe-open' : this.probe?.ran ? 'probe-closed' : ''}`;
    }
    get hasProbeObjects() {
        return this.probe?.objects?.length > 0;
    }
    get probeRows() {
        return (this.probe?.objects ?? []).map((o) => ({
            ...o,
            text: o.readable ? `${o.count} records` : 'Nothing',
            cellClass: o.readable ? 'leak' : ''
        }));
    }

    handleFilter(event) {
        const sev = event.currentTarget.dataset.sev;
        this.filter = this.filter === sev ? 'All' : sev;
    }

    async handleScan() {
        await this.run(async () => {
            this.scan = await runScan();
            this.filter = 'All';
            if (!this.probeSite && this.scan.sites?.length) {
                this.selectSite(this.scan.sites[0].label || this.scan.sites[0].name);
            }
        });
    }

    handleProbeSite(event) {
        this.selectSite(event.detail.value);
    }

    selectSite(name) {
        this.probeSite = name;
        const site = (this.scan?.sites ?? []).find((s) => (s.label || s.name) === name);
        this.probeUrl = site?.baseUrl ?? this.probeUrl;
    }

    handleProbeUrl(event) {
        this.probeUrl = event.target.value;
    }

    async handleProbe() {
        await this.run(async () => {
            this.probe = await runLiveTest({ siteName: this.probeSite || 'Site', baseUrl: this.probeUrl });
        });
    }

    async handleSchedule() {
        await this.run(async () => {
            await scheduleWeekly();
            this.toast('Weekly scan scheduled', 'GuestShield AI will scan every Monday at 6am and alert you about critical findings.', 'success');
        });
    }

    async loadHistory() {
        await this.run(async () => {
            this.history = await getHistory();
        });
    }

    async run(action) {
        this.busy = true;
        try {
            await action();
        } catch (error) {
            this.toast('Something went wrong', error?.body?.message || error?.message || 'Unknown error', 'error');
        } finally {
            this.busy = false;
        }
    }

    toast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}
