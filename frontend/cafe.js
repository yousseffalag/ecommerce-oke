const photos=import.meta.glob('./photos/*.jpg',{eager:true,import:'default'});
export const photo=slug=>photos['./photos/'+slug+'.jpg'];
const recipes=[["cappuccino","Cappuccino","Cafés","Espresso, lait et mousse veloutée"],
  ["latteGlace","Latte glacé","Glacés","Double espresso sur lait frais et glaçons"],
  ["matcha","Matcha latte","Thés","Thé vert japonais et lait mousseux"],
  ["croissant","Croissant pur beurre","Pâtisseries","Feuilletage doré au beurre"],
  ["espresso","Espresso","Cafés","Café court, intense et corsé"],
  ["latte","Café latte","Cafés","Espresso doux et lait chaud"],
  ["caramel","Caramel glacé","Glacés","Latte glacé et caramel"],
  ["cookie","Cookie chocolat","Pâtisseries","Pépites de chocolat noir"],
  ["americano","Americano","Cafés","Espresso allongé à l’eau chaude"],
  ["the","Thé glacé citron","Thés","Thé noir, citron vert et menthe"],
  ["brownie","Brownie fondant","Pâtisseries","Chocolat noir et cœur fondant"],
  ["frappe","Moka frappé","Glacés","Chocolat, lait et café mixés"]];
export const fold=value=>String(value??'').normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase().trim();
export function productInfo(product){
  const match=recipes.findIndex(([slug,name])=>'moka-'+slug===product.id || fold(name)===fold(product.name));
  const [slug,,category,description]=recipes[match]||['grains','','Autres',''];
  return {...product,category,description,image:photo(slug),rank:match<0?99:match};
}
export {money,total,units,displayDate,report} from './sales';

const base=(import.meta.env.VITE_API_URL||'').replace(/\/$/,'');
export async function request(path,{token,body,method,signal}={}){
  const res=await fetch(base+path,{
    method:method||(body?'POST':'GET'),
    headers:{...(token?{Authorization:'Bearer '+token}:{}),...(body?{'Content-Type':'application/json'}:{})},
    body:body?JSON.stringify(body):undefined,
    signal:signal||AbortSignal.timeout(25000),cache:'no-store',credentials:'omit',redirect:'error'
  });
  if(!res.ok){
    const message={
      400:'Vérifiez les informations saisies.',401:token?'Session expirée. Reconnectez-vous.':'Identifiant ou mot de passe incorrect.',
      403:'Vous avez un accès en lecture seule.',404:'Élément introuvable.',
      409:'Le tarif ou la quantité a changé. Actualisez la carte.',422:'Client ou produit introuvable.',
      429:'Trop de tentatives. Réessayez dans une minute.'
    }[res.status]||'Service indisponible. Réessayez dans quelques instants.';
    throw Object.assign(new Error(message),{status:res.status});
  }
  const text=await res.text();
  return text?JSON.parse(text):null;
}
export const message=err=>err.status?err.message:'Connexion interrompue. Vérifiez vos données avant de réessayer.';
export async function collect(api,key){
  let page=0,rows=[],more;
  do{
    const history=key==='orders';
    const data=await api(history?'/bills/history?page='+page:'/api/'+key+'?size=100&sort=id,asc&page='+page);
    const items=history?data.orders:data._embedded?.[key]||[];
    rows.push(...items);
    more=history?data.hasNext:page+1<data.page.totalPages;
    page++;
  }while(more);
  return [...new Map(rows.map(o=>[o.id,o])).values()];
}
