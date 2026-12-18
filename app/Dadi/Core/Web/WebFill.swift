import Foundation

/// A field on a page that Chaavi can fill.
struct WebField: Sendable, Equatable {
    /// What the field takes.
    enum Kind: String, Sendable {
        case username, password, code
    }

    let kind: Kind
    /// The page's host, which the logins are matched to.
    let host: String
}

/// What goes into the page: a login's username and password, or a one-time code. Nothing here is logged or kept.
struct WebFillValues: Sendable {
    let kind: WebField.Kind
    var username: String?
    var password: String?
    var code: String?
}

/// The scripts that find fields and fill them.
enum WebFill {
    /// A document-start script that tells the `dadiField` handler which kind of field has focus (a password, a one-time code or
    /// a username), and when none does, and keeps the focused field for the fill.
    static let focusScript = """
    (()=>{const kind=(el)=>{if(!(el instanceof HTMLInputElement))return null;const t=(el.type||'text').toLowerCase();const ac=(el.autocomplete||'').toLowerCase();\
    const hint=((el.name||'')+' '+(el.id||'')+' '+(el.getAttribute('aria-label')||'')+' '+(el.placeholder||'')).toLowerCase();\
    if(t==='password')return 'password';\
    if(ac.includes('one-time-code')||/(otp|totp|2fa|verification code|security code|one.time)/.test(hint))return 'code';\
    if(['text','email','tel'].includes(t)&&(ac.includes('username')||ac.includes('email')||/(user|login|email)/.test(hint)))return 'username';return null;};\
    const tell=(k)=>{try{window.webkit.messageHandlers.dadiField.postMessage({kind:k});}catch(x){}};\
    document.addEventListener('focusin',e=>{const k=kind(e.target);window.__dadiField=k?e.target:null;tell(k);},true);\
    document.addEventListener('focusout',()=>{setTimeout(()=>{if(!document.activeElement||document.activeElement===document.body){window.__dadiField=null;tell(null);}},150);},true);})();
    """

    /// The body of the function that fills the page, given `kind`, `username`, `password` and `code`: values go in through the
    /// native setter with `input` and `change` events, so the page's own scripts see them, and nothing is submitted.
    static let fillBody = """
    const set=(el,v)=>{const d=Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set;d.call(el,v);el.dispatchEvent(new Event('input',{bubbles:true}));el.dispatchEvent(new Event('change',{bubbles:true}));};
    const f=window.__dadiField||document.activeElement;
    if(kind==='code'){if(f&&f.tagName==='INPUT')set(f,code);return;}
    const pw=(f&&f.type==='password')?f:document.querySelector('input[type=password]');
    if(pw&&password!==null)set(pw,password);
    if(username!==null){let u=(f&&f.tagName==='INPUT'&&f.type!=='password')?f:null;
    if(!u&&pw){const all=[...document.querySelectorAll('input')];const i=all.indexOf(pw);for(let j=i-1;j>=0;j--){const t=(all[j].type||'text').toLowerCase();if(['text','email','tel'].includes(t)){u=all[j];break;}}}
    if(u)set(u,username);}
    """
}
