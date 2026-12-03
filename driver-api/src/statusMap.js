/** Frozen SOP status contract (see integration/STATUS_MAP.md). */

const STATUS = {
  ACC: 'ACC',
  PKU: 'PKU',
  ARR: 'ARR',
  SRT: 'SRT',
  SHB: 'SHB',
  HUB: 'HUB',
  GWD: 'GWD',
  OFD: 'OFD',
  DRS: 'DRS',
  POD: 'POD',
  UND: 'UND',
  OVN: 'OVN',
  SCF: 'SCF',
  RTN: 'RTN',
  N13: 'N13',
  N12: 'N12',
  N9: 'N9',
  BDE: 'BDE',
  INB: 'INB',
  RDL: 'RDL',
  RSC: 'RSC',
  ADR: 'ADR',
  HLD: 'HLD',
  CAN: 'CAN',
};

/** Map API scan → t_consignment.cn_status (null = do not change CN status). */
const TO_CN_STATUS = {
  ACC: null,
  PKU: 'INB',
  ARR: 'INB',
  GWD: 'INB',
  SRT: 'SHB',
  SHB: 'SHB',
  HUB: 'SHB',
  OFD: 'OFD',
  DRS: 'DRS',
  POD: 'POD',
  UND: 'UND',
  OVN: 'UND',
  SCF: 'SHB',
  RTN: 'RTS',
  N13: 'UTL',
  N12: 'UND',
  N9: 'UND',
  BDE: 'BDE',
  RDL: 'UND',
  RSC: 'OFD',
  ADR: 'UND',
  HLD: 'INB',
  CAN: 'CAN',
};

/** Customer-facing labels (web tracking) — SOP shipment flow. */
const CUSTOMER_LABEL = {
  BDE: 'Order Confirmed',
  ACC: 'Awaiting Pickup',
  PKU: 'Shipment Picked Up',
  ARR: 'Arrived at Origin Hub',
  GWD: 'Departed Hub',
  SRT: 'Sorting in Progress',
  HUB: 'Arrived at Destination Hub',
  SHB: 'Arrived at Delivery Station',
  OFD: 'Out for Delivery',
  DRS: 'Out for Delivery',
  SCF: 'Awaiting Collection at Station',
  CPA: 'At Collection Point',
  CPI: 'Awaiting Collection at Station',
  SCN: 'Awaiting Collection at Station',
  POD: 'Delivered',
  PCC: 'Delivered',
  PFP: 'Delivered',
  PCB: 'Delivered',
  UND: 'Unsuccessful Delivery Attempt',
  OVN: 'Awaiting Redelivery',
  RDL: 'Awaiting Redelivery',
  RSC: 'Customer Request Reschedule',
  ADR: 'Address Issue',
  HLD: 'Shipment Held',
  N13: 'Lost Shipment',
  N12: 'Damaged Parcel',
  N9: 'Damaged Parcel',
  RTN: 'Return to Sender',
  RTS: 'Return to Sender',
  UTL: 'Lost Shipment',
  INB: 'In Transit',
  MNF: 'In Transit',
  CAN: 'Cancelled',
};

const PIPELINE = [
  STATUS.ACC,
  STATUS.PKU,
  STATUS.ARR,
  STATUS.SRT,
  STATUS.SHB,
  STATUS.OFD,
  STATUS.DRS,
  STATUS.POD,
  STATUS.UND,
];

const TRACK_STATUS_LIST = [
  'ACC',
  'PKU',
  'ARR',
  'SRT',
  'SHB',
  'HUB',
  'GWD',
  'OFD',
  'DRS',
  'POD',
  'UND',
  'OVN',
  'SCF',
  'RTN',
  'N13',
  'N12',
  'N9',
  'BDE',
];

function customerLabelOf(code) {
  if (!code) return 'Order Confirmed';
  const key = String(code).trim().toUpperCase();
  return CUSTOMER_LABEL[key] || 'In Transit';
}

function friendlyPlace(locId) {
  const loc = String(locId || '')
    .trim()
    .toUpperCase();
  if (!loc) return '';
  const known = {
    BKI: 'Kota Kinabalu',
    KUL: 'Kota Kinabalu',
    SDK: 'Sandakan',
    TWU: 'Tawau',
    SBH325: 'Kota Kinabalu receiving hub',
    SBH326: 'Kota Kinabalu delivery station',
    805: 'Kota Kinabalu sorting centre',
    'SDK-ST1': 'Sandakan station',
    'TWU-ST1': 'Tawau station',
  };
  return known[loc] || loc;
}

/** Customer timeline sentence (no ops jargon / internal notes). */
function detailLabelOf(code, locId) {
  const key = String(code || '')
    .trim()
    .toUpperCase();
  const place = friendlyPlace(locId);
  const at = place ? ` at our ${place}` : '';
  const from = place ? ` from ${place}` : '';
  const inPlace = place ? ` in ${place}` : '';

  switch (key) {
    case 'BDE':
      return 'Your order has been confirmed and is awaiting pickup';
    case 'ACC':
      return 'A courier has been assigned — your parcel is awaiting pickup';
    case 'PKU':
      return place
        ? `Your parcel has been picked up from the sender${inPlace}`
        : 'Your parcel has been picked up from the sender';
    case 'ARR':
      return place
        ? `Your parcel has arrived at the origin hub${inPlace}`
        : 'Your parcel has arrived at the origin hub';
    case 'SRT':
    case 'MNF':
      return place
        ? `Your parcel is being sorted${at}`
        : 'Your parcel is being sorted at our hub';
    case 'GWD':
      return place
        ? `Your parcel has departed from our ${place}`
        : 'Your parcel has departed from the hub';
    case 'INB':
      return place
        ? `Your parcel is in transit${from}`
        : 'Your parcel is in transit';
    case 'HUB':
      return place
        ? `Your parcel has arrived at the destination hub${inPlace}`
        : 'Your parcel has arrived at the destination hub';
    case 'SHB':
      return place
        ? `Your parcel has arrived at the delivery station${inPlace}`
        : 'Your parcel has arrived at the delivery station';
    case 'OFD':
      return place
        ? `Your parcel is out for delivery${from}`
        : 'Your parcel is out for delivery';
    case 'DRS':
      return 'Your parcel is with the courier for delivery';
    case 'SCF':
      return place
        ? `Please collect your parcel at the station${inPlace}`
        : 'Please collect your parcel at the station';
    case 'CPA':
      return place
        ? `Your parcel has arrived at the collection point${inPlace} — we are confirming with you`
        : 'Your parcel has arrived at the collection point — we are confirming with you';
    case 'SCN':
      return 'We have sent you a notice to collect your parcel at the station';
    case 'CPI':
      return place
        ? `Your parcel is ready for pickup at the collection point${inPlace}`
        : 'Your parcel is ready for pickup at the collection point';
    case 'POD':
    case 'PCC':
    case 'PFP':
    case 'PCB':
      return 'Your parcel has been delivered successfully';
    case 'UND':
      return place
        ? `Delivery was attempted${inPlace} but was unsuccessful — we will try again`
        : 'Delivery was attempted but was unsuccessful — we will try again';
    case 'OVN':
    case 'RDL':
      return place
        ? `A second delivery is being scheduled${inPlace}`
        : 'A second delivery is being scheduled';
    case 'RSC':
      return 'The delivery time has been rescheduled at the customer’s request';
    case 'ADR':
      return place
        ? `The delivery address needs to be confirmed${inPlace}`
        : 'The delivery address needs to be confirmed';
    case 'HLD':
      return place
        ? `Your parcel is temporarily on hold${inPlace}`
        : 'Your parcel is temporarily on hold';
    case 'RTN':
    case 'RTS':
      return 'Your parcel is being returned to the sender';
    case 'N13':
    case 'UTL':
      return 'Your parcel is recorded as lost — our team is following up';
    case 'N12':
    case 'N9':
      return 'Your parcel was reported damaged — our team is following up';
    case 'CAN':
      return 'This order has been cancelled';
    default:
      return customerLabelOf(key);
  }
}

function isTerminalDelivered(code) {
  return ['POD', 'PCC', 'PFP', 'PCB'].includes(String(code || '').toUpperCase());
}

/**
 * Sprint 1 pipeline + legacy pickup/delivery compatibility.
 * @param {string} jobType pickup|delivery|pipeline
 * @param {string|null} fromApiStatus last mobile/ops scan
 * @param {string} toStatus next scan
 */
function isAllowedTransition(jobType, fromApiStatus, toStatus) {
  const from = fromApiStatus ? String(fromApiStatus).toUpperCase() : null;
  const to = String(toStatus).toUpperCase();

  if (!Object.values(STATUS).includes(to) && to !== 'BDE') {
    return false;
  }

  // Always allow first assignment accept
  if (to === STATUS.ACC) return true;

  // Happy-path pipeline (ops + driver)
  const pipelineNext = {
    null: [STATUS.ACC, STATUS.PKU, STATUS.BDE],
    BDE: [STATUS.ACC, STATUS.PKU],
    ACC: [STATUS.PKU],
    PKU: [STATUS.ARR, STATUS.HUB, STATUS.GWD],
    GWD: [STATUS.INB, STATUS.ARR, STATUS.HUB, STATUS.SHB],
    INB: [STATUS.HUB, STATUS.ARR, STATUS.SHB, STATUS.GWD],
    ARR: [STATUS.SRT, STATUS.GWD, STATUS.SHB],
    SRT: [STATUS.GWD, STATUS.SHB, STATUS.INB, STATUS.OFD, STATUS.DRS],
    SHB: [STATUS.OFD, STATUS.DRS, STATUS.SCF, STATUS.OVN],
    HUB: [STATUS.SRT, STATUS.SHB, STATUS.GWD, STATUS.OFD, STATUS.DRS],
    OFD: [STATUS.POD, STATUS.UND, STATUS.OVN, STATUS.DRS, STATUS.SCF],
    DRS: [STATUS.POD, STATUS.UND, STATUS.OVN, STATUS.OFD],
    UND: [STATUS.OVN, STATUS.OFD, STATUS.DRS, STATUS.RTN, STATUS.RDL],
    RDL: [STATUS.OFD, STATUS.SCF, STATUS.RTN],
    RSC: [STATUS.OFD, STATUS.SCF, STATUS.RTN],
    OVN: [STATUS.OFD, STATUS.DRS, STATUS.SCF, STATUS.RTN],
    SCF: [STATUS.POD, STATUS.RTN],
  };

  const allowed = pipelineNext[from] || pipelineNext.null;
  if (allowed.includes(to)) return true;

  // Legacy pickup-only path
  if (jobType === 'pickup') {
    if (to === STATUS.PKU) return !from || from === STATUS.ACC || from === STATUS.BDE;
    if (to === STATUS.HUB) return from === STATUS.PKU || from === STATUS.ACC;
    return false;
  }

  // Legacy delivery-only path
  if (jobType === 'delivery') {
    if (to === STATUS.DRS || to === STATUS.OFD) {
      return (
        !from ||
        ['ACC', 'PKU', 'ARR', 'SRT', 'SHB', 'HUB', 'OFD', 'DRS', 'OVN', 'UND'].includes(
          from,
        )
      );
    }
    if (to === STATUS.POD || to === STATUS.UND) {
      return !from || from === STATUS.DRS || from === STATUS.OFD;
    }
  }

  return false;
}

/** Next allowed scans for UI hints. */
function nextAllowedScans(fromApiStatus) {
  const from = fromApiStatus ? String(fromApiStatus).toUpperCase() : null;
  const pipelineNext = {
    null: [STATUS.ACC, STATUS.PKU],
    BDE: [STATUS.ACC, STATUS.PKU],
    ACC: [STATUS.PKU],
    PKU: [STATUS.ARR, STATUS.HUB],
    ARR: [STATUS.SRT, STATUS.SHB],
    SRT: [STATUS.SHB, STATUS.OFD],
    SHB: [STATUS.OFD, STATUS.DRS],
    HUB: [STATUS.SRT, STATUS.SHB, STATUS.OFD],
    OFD: [STATUS.POD, STATUS.UND],
    DRS: [STATUS.POD, STATUS.UND],
    UND: [STATUS.OFD, STATUS.OVN],
    OVN: [STATUS.OFD],
    SCF: [STATUS.POD],
    POD: [],
  };
  return pipelineNext[from] || pipelineNext.null;
}

module.exports = {
  STATUS,
  TO_CN_STATUS,
  CUSTOMER_LABEL,
  PIPELINE,
  TRACK_STATUS_LIST,
  customerLabelOf,
  detailLabelOf,
  isTerminalDelivered,
  isAllowedTransition,
  nextAllowedScans,
};
