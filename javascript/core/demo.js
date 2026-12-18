// The core edition's behaviour. Each button shows one part of the API client; see the README for the full steps.
// Only @synqt/core is imported. There is no @synqt/ui here, so no sheet, no Payment Web App and no UI-only helpers
// (directPaymentMethods, payerMessage). Payment options and status are shown as codes and raw values.
import {Synqt, Money} from '@synqt/core';

const byId = (id) => document.getElementById(id);
const fieldValue = (id) => byId(id).value.trim();
const log = (message) => (byId('output').textContent = `${new Date().toLocaleTimeString()}  ${message}\n` + byId('output').textContent);

// Same rule as the UI edition: https only. Prefilled with the parent folder's return.html when served over https.
byId('returnURL').value = location.protocol === 'https:' ? new URL('../return.html', location.href).href : 'https://example.com/return';

const payin = () => new Synqt(fieldValue('environment')).payin({
    token: fieldValue('token'),
    payinID: fieldValue('idPayin'),
    money: new Money(fieldValue('amount'), fieldValue('currencyCode')),
    returnURL: fieldValue('returnURL'),
    callbackURL: 'https://example.com/synqt/callback', // your backend in a real integration
});

// The payin last paid, so Get status asks about it even if the fields change afterwards. A new paste clears it.
let paid;

// Every button reports its result or error in the output area.
const action = (id, run) => byId(id).addEventListener('click', async () => {
    try {
        const out = await run();
        if (out !== undefined) log(typeof out === 'string' ? out : JSON.stringify(out, null, 2));
    } catch (error) {
        log(`${error.name}: ${error.message}`);
    }
});

action('usePaste', () => {
    const pasted = JSON.parse(fieldValue('paste'));
    for (const field of ['environment', 'idPayin', 'token', 'amount', 'currencyCode']) if (pasted[field]) byId(field).value = pasted[field];
    paid = undefined;
    return `Using payin ${pasted.idPayin}`;
});

// Methods SYNQT offers for this payin, each with its bank or provider codes. Codes only: names come from the UI edition.
action('options', async () => {
    const offered = await payin().availablePaymentOptions();
    return `${offered.length} offered\n` + offered.map((option) => {
        const operators = option.operators.map((operator) => operator.code).join(', ');
        return `${option.code}${operators ? `  operators: ${operators}` : ''}`;
    }).join('\n');
});

// Needs a token with GET /payment-operators; a PAYIN_CREATE token does not have it.
action('operators', async () => {
    const operators = await new Synqt(fieldValue('environment')).paymentOperators({token: fieldValue('token')});
    return `${operators.length} payment operators\n` + operators.map((operator) => `${operator.code}  ${operator.name}`).join('\n');
});

// One fixed method, with dummy payer data only. OFFLINE needs a last name when a name is sent; empty optional fields are left out.
action('pay', async () => {
    const customerName = Object.fromEntries([['firstName', fieldValue('firstName')], ['lastName', fieldValue('lastName')]].filter(([, value]) => value));
    paid = payin();
    // SYNQT wants a bank for OFFLINE, so the first one it lists is sent.
    const bank = (await paid.availablePaymentOptions()).find((option) => option.code === 'OFFLINE')?.operators[0];
    if (!bank) throw new Error('SYNQT lists no bank for OFFLINE on this payin');
    const result = await paid.create({paymentMethodCode: 'OFFLINE', paymentOperatorCode: bank.code, emailAddress: fieldValue('emailAddress'), customerName});
    followStatus(paid);
    // The instructions and redirect URL are not shown: they hold deep links and QR codes the payer uses.
    return result.type === 'redirect'
        ? `Payment sent. SYNQT asked for a ${result.httpMethod} redirect, which this edition does not open.`
        : 'Payment sent. SYNQT returned payer instructions, which this edition does not display.';
});

action('status', async () => {
    const checked = paid ?? payin();
    log(`Checking ${checked.id} on ${fieldValue('environment')}`);
    const status = await checked.status();
    showStatus(status);
    return status;
});

// The pill shows the payin's status, checked every 5 seconds from the moment a payment is sent until it is final.
let following;
const colours = {SUCCESS: 'green', FAILED: 'crimson', REFUSED: 'crimson', PROCESSING: 'darkorange'};

function showStatus(payinStatus) {
    byId('pill').textContent = payinStatus.status;
    byId('pill').style.background = colours[payinStatus.status] || 'gray';
}

function followStatus(followedPayin) {
    clearInterval(following);
    const check = async () => {
        try {
            const payinStatus = await followedPayin.status();
            showStatus(payinStatus);
            if (payinStatus.isFinal) clearInterval(following);
        } catch (error) {
            if (error.httpCode === 410) return; // SYNQT has no payin with this ID yet
            log(`Status: ${error.message}`);
            if (error.httpCode) clearInterval(following); // a refusal such as 401 will not fix itself; network errors retry
        }
    };
    following = setInterval(check, 5000);
    check();
}
