// Lazily load local assets only. Label pixels remain in the browser worker.
(() => {
 let loading;
 window.invoraReadLabel=async(bytes)=>{
  if(!window.Tesseract){
   loading??=new Promise((resolve,reject)=>{const s=document.createElement('script');s.src=new URL('ocr/tesseract.min.js',document.baseURI);s.onload=resolve;s.onerror=()=>{loading=undefined;reject(new Error('OCR assets unavailable'));};document.head.append(s);});
   await loading;
  }
  const base=new URL('ocr/',document.baseURI).href;
  const worker=await window.Tesseract.createWorker('eng',1,{workerPath:base+'worker.min.js',corePath:base,langPath:base,gzip:true});
  const url=URL.createObjectURL(new Blob([bytes],{type:'image/jpeg'}));
  try{return (await worker.recognize(url)).data.text;}
  finally{URL.revokeObjectURL(url);await worker.terminate();}
 };
})();
